import 'dart:async';
import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/common/chess.dart';
import 'package:lichess_mobile/src/model/practice/tactical_drill.dart';
import 'package:lichess_mobile/src/model/settings/board_preferences.dart';
import 'package:lichess_mobile/src/styles/styles.dart';
import 'package:lichess_mobile/src/utils/navigation.dart';
import 'package:lichess_mobile/src/widgets/ad_banner.dart';
import 'package:lichess_mobile/src/widgets/board.dart';
import 'package:lichess_mobile/src/widgets/feedback.dart';
import 'package:lichess_mobile/src/widgets/platform.dart';
import 'package:material_ui/material_ui.dart';

enum _DrillFeedback() {
  none,
  keepGoing,
  correct,
  tryAgain,
}

/// Offline tactical drill trainer with motif/difficulty/unsolved filters, auto-flip orientation,
/// multi-move auto-replies, 60s Rush mode, persisted stats, and custom FEN/PGN loading.
class const TacticalDrillScreen({super.key}) extends ConsumerStatefulWidget {
  static Route<dynamic> buildRoute() {
    return buildScreenRoute(screen: const TacticalDrillScreen());
  }

  @override
  ConsumerState<TacticalDrillScreen> createState() => _TacticalDrillScreenState();
}

class _TacticalDrillScreenState() extends ConsumerState<TacticalDrillScreen> {
  static const _kRushDurationSeconds = 60;
  static const _kRushMaxStrikes = 3;

  final _random = math.Random();
  TacticalMotif? _selectedMotif;
  DrillDifficulty? _selectedDifficulty;
  bool _unsolvedOnly = false;
  late TacticalDrill _currentDrill;
  TacticalDrill? _customDrill;

  late Position _position;
  late Side _drillOrientation;
  late ChessboardController _controller;
  Move? _lastMove;
  int _moveStep = 0;
  int _sessionToken = 0;
  bool _isOpponentReplying = false;
  _DrillFeedback _feedback = _DrillFeedback.none;
  bool _showHint = false;
  bool _showAnswer = false;

  Timer? _rushTimer;
  bool _isRushActive = false;
  bool _isRushFinished = false;
  int _rushSecondsLeft = _kRushDurationSeconds;
  int _rushSolved = 0;
  int _rushStrikes = 0;

  TacticalDrill get _activeDrill => _customDrill ?? _currentDrill;

  List<TacticalDrill> _drillsMatching({
    required TacticalMotif? motif,
    required DrillDifficulty? difficulty,
    bool unsolvedOnly = false,
    Set<String> solvedIds = const {},
  }) {
    return kBuiltInTacticalDrills
        .where(
          (d) =>
              (motif == null || d.motif == motif) &&
              (difficulty == null || d.difficulty == difficulty) &&
              (!unsolvedOnly || !solvedIds.contains(d.id)),
        )
        .toList();
  }

  List<TacticalDrill> _filteredDrills(Set<String> solvedIds) {
    final matches = _drillsMatching(
      motif: _selectedMotif,
      difficulty: _selectedDifficulty,
      unsolvedOnly: _unsolvedOnly,
      solvedIds: solvedIds,
    );
    if (matches.isNotEmpty) return matches;
    final fallback = _drillsMatching(motif: _selectedMotif, difficulty: _selectedDifficulty);
    return fallback.isNotEmpty ? fallback : kBuiltInTacticalDrills;
  }

  String _formatMoveHint(String uci) {
    if (uci.length < 4) return uci;
    final from = uci.substring(0, 2);
    final to = uci.substring(2, 4);
    final promo = uci.length > 4 ? '=${uci.substring(4).toUpperCase()}' : '';
    return '$from → $to$promo';
  }

  @override
  void initState() {
    super.initState();
    _currentDrill = kBuiltInTacticalDrills.first;
    _position = _currentDrill.toPosition();
    _drillOrientation = _position.turn;
    _controller = ChessboardController(game: _buildGameData());
  }

  @override
  void dispose() {
    _rushTimer?.cancel();
    _sessionToken++;
    _controller.dispose();
    super.dispose();
  }

  GameData _buildGameData() {
    final boardPrefs = ref.read(boardPreferencesProvider);
    final isSolved = _feedback == _DrillFeedback.correct;
    final playerSide = isSolved || _isOpponentReplying || _isRushFinished || _position.isGameOver
        ? PlayerSide.none
        : _activeDrill.moves.isEmpty
        ? PlayerSide.both
        : _position.turn == Side.white
        ? PlayerSide.white
        : PlayerSide.black;

    return buildGameData(
      fen: _position.fen,
      variant: Variant.standard,
      position: _position,
      playerSide: playerSide,
      lastMove: _lastMove,
      castlingMethod: boardPrefs.castlingMethod,
      boardHighlights: boardPrefs.boardHighlights,
    );
  }

  void _syncBoard({bool resetPremove = true}) {
    _controller.updatePosition(_buildGameData(), resetPremove: resetPremove);
  }

  void _resetStateForDrill(TacticalDrill drill, {bool isCustom = false}) {
    _sessionToken++;
    if (isCustom) {
      _customDrill = drill;
    } else {
      _customDrill = null;
      _currentDrill = drill;
    }
    _position = drill.toPosition();
    _drillOrientation = _position.turn;
    _lastMove = null;
    _moveStep = 0;
    _isOpponentReplying = false;
    _feedback = _DrillFeedback.none;
    _showHint = false;
    _showAnswer = false;
  }

  void _loadDrill(TacticalDrill drill, {bool isCustom = false}) {
    setState(() {
      _resetStateForDrill(drill, isCustom: isCustom);
    });
    _controller.clearDrawnShapes();
    _syncBoard();
  }

  void _selectMotif(TacticalMotif? motif) {
    final solvedIds = ref.read(tacticalDrillProgressProvider).solvedIds;
    final nextDifficulty =
        motif == null || _drillsMatching(motif: motif, difficulty: _selectedDifficulty).isNotEmpty
        ? _selectedDifficulty
        : null;
    final matches = _drillsMatching(
      motif: motif,
      difficulty: nextDifficulty,
      unsolvedOnly: _unsolvedOnly,
      solvedIds: solvedIds,
    );
    final fallback = _drillsMatching(motif: motif, difficulty: nextDifficulty);
    final nextPool = matches.isNotEmpty
        ? matches
        : fallback.isNotEmpty
        ? fallback
        : kBuiltInTacticalDrills;
    setState(() {
      _selectedMotif = motif;
      _selectedDifficulty = nextDifficulty;
      _resetStateForDrill(nextPool.first);
    });
    _controller.clearDrawnShapes();
    _syncBoard();
  }

  void _selectDifficulty(DrillDifficulty? difficulty) {
    final solvedIds = ref.read(tacticalDrillProgressProvider).solvedIds;
    final hasMatch =
        difficulty == null ||
        _drillsMatching(motif: _selectedMotif, difficulty: difficulty).isNotEmpty;
    final nextMotif = hasMatch ? _selectedMotif : null;
    final matches = _drillsMatching(
      motif: nextMotif,
      difficulty: difficulty,
      unsolvedOnly: _unsolvedOnly,
      solvedIds: solvedIds,
    );
    final fallback = _drillsMatching(motif: nextMotif, difficulty: difficulty);
    final nextPool = matches.isNotEmpty
        ? matches
        : fallback.isNotEmpty
        ? fallback
        : kBuiltInTacticalDrills;
    setState(() {
      _selectedMotif = nextMotif;
      _selectedDifficulty = difficulty;
      _resetStateForDrill(nextPool.first);
    });
    _controller.clearDrawnShapes();
    _syncBoard();
  }

  void _toggleUnsolvedOnly(bool selected) {
    final solvedIds = ref.read(tacticalDrillProgressProvider).solvedIds;
    setState(() {
      _unsolvedOnly = selected;
      final pool = _filteredDrills(solvedIds);
      if (_customDrill == null && !pool.any((d) => d.id == _currentDrill.id)) {
        _resetStateForDrill(pool.first);
      }
    });
    _controller.clearDrawnShapes();
    _syncBoard();
  }

  void _nextDrill() {
    final solvedIds = ref.read(tacticalDrillProgressProvider).solvedIds;
    final drills = _filteredDrills(solvedIds);
    final currentIndex = drills.indexWhere((d) => d.id == _currentDrill.id);
    final nextIndex = currentIndex == -1 ? 0 : (currentIndex + 1) % drills.length;
    _loadDrill(drills[nextIndex]);
  }

  void _shuffleDrill() {
    final solvedIds = ref.read(tacticalDrillProgressProvider).solvedIds;
    final pool = _isRushActive ? kBuiltInTacticalDrills : _filteredDrills(solvedIds);
    final candidates = pool.length > 1 ? pool.where((d) => d.id != _activeDrill.id).toList() : pool;
    final pick = candidates[_random.nextInt(candidates.length)];
    _loadDrill(pick);
  }

  void _resetDrill() {
    _loadDrill(_activeDrill, isCustom: _customDrill != null);
  }

  void _startRush() {
    _rushTimer?.cancel();
    final pick = kBuiltInTacticalDrills[_random.nextInt(kBuiltInTacticalDrills.length)];
    setState(() {
      _isRushActive = true;
      _isRushFinished = false;
      _rushSecondsLeft = _kRushDurationSeconds;
      _rushSolved = 0;
      _rushStrikes = 0;
      _resetStateForDrill(pick);
    });
    _controller.clearDrawnShapes();
    _syncBoard();
    _rushTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_rushSecondsLeft <= 1) {
        _finishRush();
      } else {
        setState(() {
          _rushSecondsLeft--;
        });
      }
    });
  }

  void _finishRush() {
    _rushTimer?.cancel();
    _rushTimer = null;
    _sessionToken++;
    setState(() {
      _isRushActive = false;
      _isRushFinished = true;
      _rushSecondsLeft = 0;
    });
    _syncBoard();
  }

  void _stopRush() {
    _rushTimer?.cancel();
    _rushTimer = null;
    _sessionToken++;
    setState(() {
      _isRushActive = false;
      _isRushFinished = false;
      _rushSecondsLeft = _kRushDurationSeconds;
      _rushSolved = 0;
      _rushStrikes = 0;
    });
    _syncBoard();
  }

  void _onUserMove(Move move, {bool? viaDragAndDrop}) {
    final drill = _activeDrill;
    final line = drill.moves;
    if (line.isEmpty) {
      // Free exploration mode for custom FEN/PGN positions without a target move.
      setState(() {
        _position = _position.playUnchecked(move);
        _lastMove = move;
        _feedback = _DrillFeedback.none;
      });
      _syncBoard(resetPremove: false);
      return;
    }

    if (_moveStep >= line.length) return;
    final expectedUci = line[_moveStep];
    final expectedMove = Move.parse(expectedUci);
    final actualAfter = _position.playUnchecked(move);
    final expectedAfter = expectedMove != null ? _position.playUnchecked(expectedMove) : null;
    final isExactOrEquivalentMate =
        move.uci == expectedUci ||
        (expectedAfter != null && expectedAfter.isCheckmate && actualAfter.isCheckmate);

    if (!isExactOrEquivalentMate) {
      if (_customDrill == null) {
        ref.read(tacticalDrillProgressProvider.notifier).recordMistake(drill.id);
      }
      if (_isRushActive) {
        final nextStrikes = _rushStrikes + 1;
        setState(() {
          _rushStrikes = nextStrikes;
          _feedback = _DrillFeedback.tryAgain;
        });
        if (nextStrikes >= _kRushMaxStrikes) {
          _finishRush();
          return;
        }
      } else {
        setState(() {
          _feedback = _DrillFeedback.tryAgain;
        });
      }
      // Snap back to the current step position so the user can retry immediately.
      _syncBoard();
      return;
    }

    final nextStep = _moveStep + 1;
    if (nextStep >= line.length) {
      if (_customDrill == null) {
        ref.read(tacticalDrillProgressProvider.notifier).recordCorrect(drill.id);
      }
      final rushToken = _sessionToken;
      setState(() {
        _position = actualAfter;
        _lastMove = move;
        _moveStep = nextStep;
        _feedback = _DrillFeedback.correct;
        if (_isRushActive) {
          _rushSolved++;
        }
      });
      _syncBoard();
      if (_isRushActive) {
        Future<void>.delayed(const Duration(milliseconds: 450), () {
          if (!mounted || rushToken != _sessionToken || !_isRushActive) return;
          _shuffleDrill();
        });
      }
      return;
    }

    // Play the opponent's automatic reply after a short pause for multi-move tactics.
    final replyMove = Move.parse(line[nextStep]);
    if (replyMove == null) {
      setState(() {
        _position = actualAfter;
        _lastMove = move;
        _moveStep = line.length;
        _feedback = _DrillFeedback.correct;
      });
      _syncBoard();
      return;
    }

    final token = _sessionToken;
    setState(() {
      _position = actualAfter;
      _lastMove = move;
      _moveStep = nextStep;
      _isOpponentReplying = true;
      _feedback = _DrillFeedback.keepGoing;
    });
    _syncBoard();

    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (!mounted || token != _sessionToken) return;
      final afterReply = _position.playUnchecked(replyMove);
      setState(() {
        _position = afterReply;
        _lastMove = replyMove;
        _moveStep = nextStep + 1;
        _isOpponentReplying = false;
        if (_moveStep >= line.length) {
          _feedback = _DrillFeedback.correct;
        }
      });
      _syncBoard();
    });
  }

  Future<void> _openLoadSheet() async {
    final inputController = TextEditingController();
    String? errorText;

    final loadedDrill = await showModalBottomSheet<TacticalDrill>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            void submit() {
              final result = parseCustomDrillInput(inputController.text);
              switch (result) {
                case CustomDrillParsed(:final drill):
                  Navigator.of(sheetContext).pop(drill);
                case CustomDrillParseError(:final message):
                  setSheetState(() {
                    errorText = message;
                  });
              }
            }

            Future<void> pasteFromClipboard() async {
              final data = await Clipboard.getData(Clipboard.kTextPlain);
              final text = data?.text?.trim();
              if (text == null || text.isEmpty) return;
              inputController.text = text;
              setSheetState(() {
                errorText = null;
              });
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Load FEN or PGN', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  TextField(
                    controller: inputController,
                    maxLines: 5,
                    decoration: InputDecoration(
                      hintText: 'Paste a FEN string or PGN...',
                      errorText: errorText,
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.paste),
                        tooltip: 'Paste from clipboard',
                        onPressed: pasteFromClipboard,
                      ),
                    ),
                    onChanged: (_) {
                      if (errorText != null) {
                        setSheetState(() {
                          errorText = null;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: submit, child: const Text('Load position')),
                ],
              ),
            );
          },
        );
      },
    );

    inputController.dispose();

    if (loadedDrill != null && mounted) {
      if (_isRushActive || _isRushFinished) {
        _stopRush();
      }
      _loadDrill(loadedDrill, isCustom: true);
      showSnackBar(context, 'Loaded: ${loadedDrill.title}', type: SnackBarType.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final boardPrefs = ref.watch(boardPreferencesProvider);
    final progress = ref.watch(tacticalDrillProgressProvider);
    final isTealActive = boardPrefs.boardTheme == BoardTheme.gambitForgeTeal;
    final drill = _activeDrill;
    final isSolvedBefore = _customDrill == null && progress.solvedIds.contains(drill.id);
    final appBrightness = Theme.of(context).brightness;
    final orientation = _position.turn;
    final nextTargetUci = _moveStep < drill.moves.length ? drill.moves[_moveStep] : null;

    ref.listen(
      boardPreferencesProvider.select((p) => (p.castlingMethod, p.boardHighlights)),
      (_, _) => _syncBoard(resetPremove: false),
    );

    final feedbackText = switch (_feedback) {
      _DrillFeedback.none => null,
      _DrillFeedback.keepGoing => 'Good move! Keep going…',
      _DrillFeedback.correct =>
        drill.isMultiMove ? 'Solved! Complete tactical sequence found.' : 'Correct! Well spotted.',
      _DrillFeedback.tryAgain => 'Not the best move — try again.',
    };

    return PlatformScaffold(
      extendBody: false,
      appBar: PlatformAppBar(
        title: const Text('Tactical Drills'),
        actions: [
          IconButton(
            icon: Icon(_isRushActive ? Icons.timer : Icons.timer_outlined),
            tooltip: _isRushActive ? 'Stop 60s Rush' : 'Start 60s Rush',
            onPressed: _isRushActive ? _stopRush : _startRush,
          ),
          IconButton(
            icon: Icon(isTealActive ? Icons.palette : Icons.palette_outlined),
            tooltip: isTealActive
                ? 'Switch back to default board theme'
                : 'Switch to chessgambit Teal board',
            onPressed: () {
              ref.read(boardPreferencesProvider.notifier).toggleGambitForgeTheme();
            },
          ),
          IconButton(
            icon: const Icon(Icons.upload_file_outlined),
            tooltip: 'Load FEN or PGN',
            onPressed: _openLoadSheet,
          ),
        ],
      ),
      bottomNavigationBar: const AdBanner(),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final boardSize = math.min(constraints.maxWidth - 16, constraints.maxHeight * 0.52);
            return ListView(
              padding: Styles.verticalBodyPadding,
              children: [
                if (_isRushActive || _isRushFinished) ...[
                  Padding(
                    padding: Styles.horizontalBodyPadding,
                    child: Card.filled(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Time', style: Theme.of(context).textTheme.labelSmall),
                                      Text(
                                        '${_rushSecondsLeft}s',
                                        style: Theme.of(context).textTheme.titleSmall,
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Rush solved',
                                        style: Theme.of(context).textTheme.labelSmall,
                                      ),
                                      Text(
                                        '$_rushSolved',
                                        style: Theme.of(context).textTheme.titleSmall,
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Strikes',
                                        style: Theme.of(context).textTheme.labelSmall,
                                      ),
                                      Text(
                                        '$_rushStrikes/$_kRushMaxStrikes',
                                        style: Theme.of(context).textTheme.titleSmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (_isRushFinished) ...[
                              const SizedBox(height: 10),
                              Text(
                                _rushStrikes >= _kRushMaxStrikes
                                    ? 'Rush over (3 strikes) — $_rushSolved solved!'
                                    : 'Time is up — $_rushSolved solved!',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                children: [
                                  FilledButton.icon(
                                    onPressed: _startRush,
                                    icon: const Icon(Icons.replay),
                                    label: const Text('Play again'),
                                  ),
                                  OutlinedButton(onPressed: _stopRush, child: const Text('Done')),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ] else ...[
                  Padding(
                    padding: Styles.horizontalBodyPadding,
                    child: Card.filled(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Solved', style: Theme.of(context).textTheme.labelSmall),
                                  Text(
                                    '${progress.solvedIds.length}/${kBuiltInTacticalDrills.length}',
                                    style: Theme.of(context).textTheme.titleSmall,
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Streak', style: Theme.of(context).textTheme.labelSmall),
                                  Text(
                                    '${progress.currentStreak} (best ${progress.bestStreak})',
                                    style: Theme.of(context).textTheme.titleSmall,
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Accuracy', style: Theme.of(context).textTheme.labelSmall),
                                  Text(
                                    '${progress.accuracyPercent.round()}%',
                                    style: Theme.of(context).textTheme.titleSmall,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.restart_alt),
                              tooltip: 'Reset progress stats',
                              onPressed: progress.attempts == 0 && progress.solvedIds.isEmpty
                                  ? null
                                  : () {
                                      ref.read(tacticalDrillProgressProvider.notifier).reset();
                                    },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: Styles.horizontalBodyPadding,
                    child: Row(
                      spacing: 8,
                      children: [
                        FilterChip(
                          label: const Text('All'),
                          selected: _customDrill == null && _selectedMotif == null,
                          onSelected: (_) => _selectMotif(null),
                        ),
                        for (final motif in TacticalMotif.values)
                          FilterChip(
                            label: Text(motif.label),
                            selected: _customDrill == null && _selectedMotif == motif,
                            onSelected: (_) => _selectMotif(motif),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: Styles.horizontalBodyPadding,
                    child: Row(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('All levels'),
                          selected: _customDrill == null && _selectedDifficulty == null,
                          onSelected: (_) => _selectDifficulty(null),
                        ),
                        for (final difficulty in DrillDifficulty.values)
                          ChoiceChip(
                            label: Text(difficulty.label),
                            selected: _customDrill == null && _selectedDifficulty == difficulty,
                            onSelected: (_) => _selectDifficulty(difficulty),
                          ),
                        FilterChip(
                          label: const Text('Unsolved'),
                          selected: _customDrill == null && _unsolvedOnly,
                          onSelected: _toggleUnsolvedOnly,
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Padding(
                  padding: Styles.horizontalBodyPadding,
                  child: Row(
                    children: [
                      if (isSolvedBefore) ...[
                        Icon(
                          Icons.check_circle,
                          size: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          drill.title,
                          style: Theme.of(context).textTheme.titleMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Chip(
                        label: Text(
                          _customDrill != null ? 'Custom' : drill.motif.label,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      if (_customDrill == null) ...[
                        const SizedBox(width: 4),
                        Chip(
                          label: Text(
                            drill.difficulty.label,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: Styles.horizontalBodyPadding,
                  child: Text(
                    drill.moves.isEmpty
                        ? 'Free exploration · '
                              '${orientation == Side.white ? 'White' : 'Black'} to move'
                        : drill.isMultiMove
                        ? 'Multi-move · '
                              '${orientation == Side.white ? 'White' : 'Black'} to move'
                        : '${orientation == Side.white ? 'White' : 'Black'} to move',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: BoardWidget(
                    size: boardSize,
                    controller: _controller,
                    onMove: _onUserMove,
                    orientation: _drillOrientation,
                    settings: boardPrefs.toBoardSettings(
                      Variant.standard,
                      appBrightness: appBrightness,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (feedbackText != null)
                  Padding(
                    padding: Styles.horizontalBodyPadding,
                    child: Text(
                      feedbackText,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _feedback == _DrillFeedback.tryAgain
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                if (!_isRushActive && _showHint)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Text(drill.hint, style: Theme.of(context).textTheme.bodyMedium),
                  ),
                if (!_isRushActive && _showAnswer && nextTargetUci != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                    child: Text(
                      'Best move: ${_formatMoveHint(nextTargetUci)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Padding(
                  padding: Styles.horizontalBodyPadding,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (!_isRushActive && !_isRushFinished) ...[
                        OutlinedButton.icon(
                          onPressed: () {
                            setState(() {
                              _showHint = !_showHint;
                            });
                          },
                          icon: const Icon(Icons.lightbulb_outline),
                          label: Text(_showHint ? 'Hide hint' : 'Hint'),
                        ),
                        if (nextTargetUci != null)
                          OutlinedButton.icon(
                            onPressed: () {
                              setState(() {
                                _showAnswer = !_showAnswer;
                              });
                            },
                            icon: const Icon(Icons.visibility_outlined),
                            label: Text(_showAnswer ? 'Hide move' : 'Show move'),
                          ),
                        OutlinedButton.icon(
                          onPressed: _resetDrill,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Reset'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _shuffleDrill,
                          icon: const Icon(Icons.shuffle),
                          label: const Text('Shuffle'),
                        ),
                        FilledButton.icon(
                          onPressed: _nextDrill,
                          icon: const Icon(Icons.arrow_forward),
                          label: const Text('Next drill'),
                        ),
                      ] else if (_isRushActive)
                        OutlinedButton.icon(
                          onPressed: _shuffleDrill,
                          icon: const Icon(Icons.skip_next),
                          label: const Text('Skip'),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
