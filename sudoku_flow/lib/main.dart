import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const SudokuApp());

class SudokuApp extends StatelessWidget {
  const SudokuApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Sudoku Flow',
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xff101426),
        ),
        home: const Game(),
      );
}

const levels = ['Easy', 'Medium', 'Hard', 'Expert'];
final rng = Random();

bool peer(int a, int b) =>
    a != b &&
    (a ~/ 9 == b ~/ 9 ||
        a % 9 == b % 9 ||
        (a ~/ 27 == b ~/ 27 && (a % 9) ~/ 3 == (b % 9) ~/ 3));

List<int> candidates(List<int> board, int index) => [
      for (int n = 1; n <= 9; n++)
        if (!List.generate(81, (j) => j)
            .any((j) => peer(index, j) && board[j] == n))
          n,
    ];

int countSolutions(List<int> board, int limit) {
  int best = -1;
  List<int> options = [];
  for (int i = 0; i < 81; i++) {
    if (board[i] != 0) continue;
    final current = candidates(board, i);
    if (current.isEmpty) return 0;
    if (best < 0 || current.length < options.length) {
      best = i;
      options = current;
    }
    if (options.length == 1) break;
  }
  if (best < 0) return 1;
  int total = 0;
  for (final number in options) {
    board[best] = number;
    total += countSolutions(board, limit - total);
    board[best] = 0;
    if (total >= limit) break;
  }
  return total;
}

List<int> makeSolution() {
  List<int> order() {
    final groups = [0, 1, 2]..shuffle(rng);
    return [
      for (final group in groups)
        for (final item in ([0, 1, 2]..shuffle(rng))) group * 3 + item
    ];
  }

  final rows = order();
  final columns = order();
  final numbers = [1, 2, 3, 4, 5, 6, 7, 8, 9]..shuffle(rng);
  return [
    for (final row in rows)
      for (final column in columns)
        numbers[(row * 3 + row ~/ 3 + column) % 9]
  ];
}

List<int> makePuzzle(List<int> solution, int level) {
  final board = List<int>.from(solution);
  final order = List.generate(81, (i) => i)..shuffle(rng);
  int removed = 0;
  for (final index in order) {
    if (removed >= [36, 43, 49, 54][level]) break;
    final old = board[index];
    board[index] = 0;
    if (countSolutions(board, 2) != 1) {
      board[index] = old;
    } else {
      removed++;
    }
  }
  return board;
}

String formatTime(int seconds) =>
    '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';

class Game extends StatefulWidget {
  const Game({super.key});

  @override
  State<Game> createState() => _GameState();
}

class _GameState extends State<Game> with WidgetsBindingObserver {
  List<int> solution = [];
  List<int> clues = [];
  List<int> board = [];
  List<Set<int>> notes = List.generate(81, (_) => <int>{});
  final List<Map<String, dynamic>> history = [];

  int level = 0;
  int selected = -1;
  int seconds = 0;
  int mistakes = 0;
  int hints = 0;
  int score = 0;

  bool pencil = false;
  bool paused = false;
  bool won = false;
  bool ready = false;
  bool active = true;
  bool inGame = false;
  bool hasSavedGame = false;

  // Lifetime records.
  int gamesStarted = 0;
  int gamesCompleted = 0;
  int totalScore = 0;
  int highScore = 0;
  int totalMistakes = 0;
  int totalHints = 0;
  int totalWinningSeconds = 0;
  int currentStreak = 0;
  int longestStreak = 0;
  List<int> bestTimes = List.filled(4, 0);
  List<int> winsByLevel = List.filled(4, 0);

  // Settings.
  bool highlightPeers = true;
  bool highlightSame = true;
  bool showTimer = true;
  bool autoCheck = true;
  bool haptics = true;
  bool motion = true;
  bool gradient = true;

  Timer? timer;
  SharedPreferences? prefs;

  Color bg = const Color(0xff101426);
  Color primary = const Color(0xff7965ed);
  Color secondary = const Color(0xff35c8c2);
  Color cell = const Color(0xff242b43);
  Color ink = const Color(0xfff5f3ff);
  Color accent = const Color(0xffefad69);

  final Set<String> awardedUnits = {};
  final Set<int> flashingCells = {};
  int flashVersion = 0;
  List<Map<String, dynamic>> presets = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (!active && ready) {
      saveGame();
      saveSettings();
      saveStats();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> load() async {
    prefs = await SharedPreferences.getInstance();

    try {
      final rawStats = prefs!.getString('stats');
      if (rawStats != null) {
        final data = jsonDecode(rawStats) as Map<String, dynamic>;
        gamesStarted = data['gamesStarted'] ?? 0;
        gamesCompleted = data['gamesCompleted'] ?? 0;
        totalScore = data['totalScore'] ?? 0;
        highScore = data['highScore'] ?? 0;
        totalMistakes = data['totalMistakes'] ?? 0;
        totalHints = data['totalHints'] ?? 0;
        totalWinningSeconds = data['totalWinningSeconds'] ?? 0;
        currentStreak = data['currentStreak'] ?? 0;
        longestStreak = data['longestStreak'] ?? 0;
        bestTimes = List<int>.from(data['bestTimes'] ?? List.filled(4, 0));
        winsByLevel = List<int>.from(data['winsByLevel'] ?? List.filled(4, 0));
      }

      final rawSettings = prefs!.getString('settings');
      if (rawSettings != null) {
        final data = jsonDecode(rawSettings) as Map<String, dynamic>;
        highlightPeers = data['highlightPeers'] ?? true;
        highlightSame = data['highlightSame'] ?? true;
        showTimer = data['showTimer'] ?? true;
        autoCheck = data['autoCheck'] ?? true;
        haptics = data['haptics'] ?? true;
        motion = data['motion'] ?? true;
        gradient = data['gradient'] ?? true;
      }

      final rawTheme = prefs!.getString('theme');
      if (rawTheme != null) {
        _applyThemeMap(jsonDecode(rawTheme) as Map<String, dynamic>);
      }

      final rawPresets = prefs!.getString('presets');
      if (rawPresets != null) {
        presets = List<Map<String, dynamic>>.from(
          (jsonDecode(rawPresets) as List).map(
            (item) => Map<String, dynamic>.from(item as Map),
          ),
        );
      }

      final rawGame = prefs!.getString('game');
      if (rawGame != null) {
        final data = jsonDecode(rawGame) as Map<String, dynamic>;
        List<int> ints(dynamic value) => List<int>.from(value as List);
        solution = ints(data['solution']);
        clues = ints(data['clues']);
        board = ints(data['board']);
        if (solution.length != 81 || clues.length != 81 || board.length != 81) {
          throw const FormatException('Invalid saved board');
        }
        notes = (data['notes'] as List)
            .map((item) => ints(item).toSet())
            .toList();
        level = data['level'] ?? 0;
        seconds = data['seconds'] ?? 0;
        mistakes = data['mistakes'] ?? 0;
        hints = data['hints'] ?? 0;
        score = data['score'] ?? 0;
        won = data['won'] ?? false;
        if (data['awardedUnits'] is List) {
          awardedUnits.addAll(List<String>.from(data['awardedUnits']));
        }

        // The previous release stored the active theme inside the game save.
        // Migrate it to the new standalone theme preference.
        if (rawTheme == null && data['colors'] is List) {
          _applyThemeMap({
            'colors': data['colors'],
            'gradient': data['gradient'] ?? gradient,
            'motion': data['motion'] ?? motion,
          });
        }

        // In the previous release, "score" and "wins" were lifetime totals.
        // Move the old total into Records and start the live puzzle score at zero.
        if (rawStats == null && (data['wins'] ?? 0) > 0) {
          final legacyWins = data['wins'] as int;
          final legacyTotalScore = data['score'] as int? ?? 0;
          gamesCompleted = max(gamesCompleted, legacyWins);
          gamesStarted = max(gamesStarted, legacyWins);
          totalScore = max(totalScore, legacyTotalScore);
          highScore = max(highScore, legacyTotalScore);
          score = 0;
        }
        hasSavedGame = !won;
      }
    } catch (_) {
      // A damaged or older save should not prevent the app from opening.
      solution = [];
      clues = [];
      board = [];
      hasSavedGame = false;
    }

    if (!mounted) return;
    setState(() => ready = true);

    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (active && inGame && !paused && !won && mounted) {
        setState(() => seconds++);
        if (seconds % 10 == 0) saveGame();
      }
    });
  }

  Map<String, dynamic> _themeMap() => {
        'colors': [
          bg.toARGB32(),
          primary.toARGB32(),
          secondary.toARGB32(),
          cell.toARGB32(),
          ink.toARGB32(),
          accent.toARGB32()
        ],
        'gradient': gradient,
        'motion': motion,
      };

  void _applyThemeMap(Map<String, dynamic> data) {
    final colors = List<int>.from(data['colors'] as List);
    if (colors.length < 6) return;
    bg = Color(colors[0]);
    primary = Color(colors[1]);
    secondary = Color(colors[2]);
    cell = Color(colors[3]);
    ink = Color(colors[4]);
    accent = Color(colors[5]);
    gradient = data['gradient'] ?? true;
    motion = data['motion'] ?? true;
  }

  void saveGame() {
    if (prefs == null || !ready) return;
    if (!hasSavedGame || won || board.length != 81) {
      prefs!.remove('game');
      return;
    }
    prefs!.setString(
      'game',
      jsonEncode({
        'solution': solution,
        'clues': clues,
        'board': board,
        'notes': notes.map((item) => item.toList()).toList(),
        'level': level,
        'seconds': seconds,
        'mistakes': mistakes,
        'hints': hints,
        'score': score,
        'won': won,
        'awardedUnits': awardedUnits.toList(),
      }),
    );
  }

  void saveStats() {
    if (prefs == null) return;
    prefs!.setString(
      'stats',
      jsonEncode({
        'gamesStarted': gamesStarted,
        'gamesCompleted': gamesCompleted,
        'totalScore': totalScore,
        'highScore': highScore,
        'totalMistakes': totalMistakes,
        'totalHints': totalHints,
        'totalWinningSeconds': totalWinningSeconds,
        'currentStreak': currentStreak,
        'longestStreak': longestStreak,
        'bestTimes': bestTimes,
        'winsByLevel': winsByLevel,
      }),
    );
  }

  void saveSettings() {
    if (prefs == null) return;
    prefs!.setString(
      'settings',
      jsonEncode({
        'highlightPeers': highlightPeers,
        'highlightSame': highlightSame,
        'showTimer': showTimer,
        'autoCheck': autoCheck,
        'haptics': haptics,
        'motion': motion,
        'gradient': gradient,
      }),
    );
    prefs!.setString('theme', jsonEncode(_themeMap()));
  }

  void savePresets() {
    prefs?.setString('presets', jsonEncode(presets));
  }

  void startNewGame(int selectedLevel) {
    final abandoningSavedGame = hasSavedGame;
    setState(() {
      if (abandoningSavedGame) {
        totalMistakes += mistakes;
        totalHints += hints;
        currentStreak = 0;
      }
      level = selectedLevel;
      solution = makeSolution();
      clues = makePuzzle(solution, selectedLevel);
      board = List<int>.of(clues);
      notes = List.generate(81, (_) => <int>{});
      history.clear();
      awardedUnits.clear();
      flashingCells.clear();
      selected = -1;
      seconds = 0;
      mistakes = 0;
      hints = 0;
      score = 0;
      won = false;
      paused = false;
      pencil = false;
      inGame = true;
      hasSavedGame = true;
      gamesStarted++;
    });
    saveGame();
    saveStats();
  }

  Future<void> chooseLevel() async {
    if (hasSavedGame) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Start a new puzzle?'),
          content: const Text(
            'Your current unfinished puzzle will be replaced. It cannot be restored after starting a new game.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Keep current game'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return;
    }

    final selectedLevel = await showDialog<int>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Choose difficulty'),
        children: [
          for (int i = 0; i < levels.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Text(levels[i]),
              ),
            ),
        ],
      ),
    );
    if (selectedLevel != null && mounted) startNewGame(selectedLevel);
  }

  void resumeGame() {
    if (!hasSavedGame || board.length != 81) return;
    setState(() {
      inGame = true;
      paused = false;
    });
    saveGame();
  }

  void goHome() {
    setState(() {
      inGame = false;
      paused = false;
      pencil = false;
    });
    saveGame();
  }

  void snapshot() {
    history.add({
      'board': List<int>.of(board),
      'notes': notes.map((item) => Set<int>.of(item)).toList(),
      'score': score,
      'mistakes': mistakes,
      'hints': hints,
      'awardedUnits': Set<String>.of(awardedUnits),
    });
    if (history.length > 120) history.removeAt(0);
  }

  void undo() {
    if (history.isEmpty || won || paused) return;
    final previous = history.removeLast();
    setState(() {
      board = previous['board'] as List<int>;
      notes = previous['notes'] as List<Set<int>>;
      score = previous['score'] as int;
      mistakes = previous['mistakes'] as int;
      hints = previous['hints'] as int;
      awardedUnits
        ..clear()
        ..addAll(previous['awardedUnits'] as Set<String>);
      flashingCells.clear();
    });
    saveGame();
  }

  void _awardUnit(String key, List<int> indexes, Set<int> newlyFlashing) {
    if (awardedUnits.contains(key)) return;
    if (indexes.every((index) => board[index] == solution[index])) {
      awardedUnits.add(key);
      score += 50 * (level + 1);
      newlyFlashing.addAll(indexes);
    }
  }

  void enter(int number, {bool hint = false}) {
    if (selected < 0 || clues[selected] != 0 || paused || won) return;
    final index = selected;

    if (!hint && pencil && number != 0) {
      if (board[index] != 0) return;
      snapshot();
      setState(() {
        if (!notes[index].remove(number)) notes[index].add(number);
      });
      saveGame();
      if (haptics) HapticFeedback.selectionClick();
      return;
    }

    if (board[index] == number) return;
    snapshot();
    final newlyFlashing = <int>{};
    bool completed = false;

    setState(() {
      board[index] = number;
      notes[index].clear();

      if (hint) {
        hints++;
        score = max(0, score - 30 * (level + 1));
      } else if (number != 0) {
        if (number != solution[index]) {
          mistakes++;
          score = max(0, score - 20 * (level + 1));
        } else {
          score += 10 * (level + 1);
          for (int i = 0; i < 81; i++) {
            if (peer(index, i)) notes[i].remove(number);
          }

          final row = index ~/ 9;
          final column = index % 9;
          final boxRow = row ~/ 3;
          final boxColumn = column ~/ 3;
          _awardUnit(
            'row-$row',
            [for (int c = 0; c < 9; c++) row * 9 + c],
            newlyFlashing,
          );
          _awardUnit(
            'column-$column',
            [for (int r = 0; r < 9; r++) r * 9 + column],
            newlyFlashing,
          );
          _awardUnit(
            'box-${boxRow * 3 + boxColumn}',
            [
              for (int r = boxRow * 3; r < boxRow * 3 + 3; r++)
                for (int c = boxColumn * 3; c < boxColumn * 3 + 3; c++)
                  r * 9 + c
            ],
            newlyFlashing,
          );
        }
      }

      if (board.every((value) => value != 0) &&
          List.generate(81, (i) => board[i] == solution[i]).every((v) => v)) {
        won = true;
        hasSavedGame = false;
        completed = true;
        final speedBonus = max(0, 300 - seconds) * (level + 1) ~/ 10;
        score += speedBonus;
      }

      if (newlyFlashing.isNotEmpty) {
        flashingCells.addAll(newlyFlashing);
        flashVersion++;
      }
    });

    if (haptics) HapticFeedback.selectionClick();
    saveGame();

    if (newlyFlashing.isNotEmpty) {
      final cellsToClear = Set<int>.of(newlyFlashing);
      Future<void>.delayed(const Duration(milliseconds: 1050), () {
        if (!mounted) return;
        setState(() => flashingCells.removeAll(cellsToClear));
      });
    }

    if (completed) {
      recordWin();
      showVictory();
    }
  }

  void recordWin() {
    setState(() {
      gamesCompleted++;
      totalScore += score;
      highScore = max(highScore, score);
      totalMistakes += mistakes;
      totalHints += hints;
      totalWinningSeconds += seconds;
      currentStreak++;
      longestStreak = max(longestStreak, currentStreak);
      winsByLevel[level]++;
      if (bestTimes[level] == 0 || seconds < bestTimes[level]) {
        bestTimes[level] = seconds;
      }
    });
    saveStats();
    saveGame();
  }

  void showVictory() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cell,
        title: const Text('Beautifully solved!'),
        content: SizedBox(
          width: 300,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutBack,
                builder: (context, value, child) =>
                    Transform.scale(scale: value, child: child),
                child: const Icon(
                  Icons.emoji_events_rounded,
                  color: Color(0xffffc66b),
                  size: 76,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 76,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 1200),
                  builder: (context, value, child) => CustomPaint(
                    painter: _ConfettiPainter(value, primary, secondary, accent),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
              Text(
                '+$score points',
                style: TextStyle(
                  color: accent,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                '${levels[level]}  •  ${formatTime(seconds)}  •  $mistakes mistakes',
                textAlign: TextAlign.center,
                style: TextStyle(color: ink.withValues(alpha: .75)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              goHome();
            },
            child: const Text('Home'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              chooseLevel();
            },
            child: const Text('Play again'),
          ),
        ],
      ),
    );
  }

  void hint() {
    if (paused || won) return;
    final empty = [
      for (int i = 0; i < 81; i++)
        if (board[i] != solution[i] && clues[i] == 0) i
    ];
    if (empty.isEmpty) return;
    final index = empty.first;
    setState(() => selected = index);
    enter(solution[index], hint: true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Hint: row ${index ~/ 9 + 1}, column ${index % 9 + 1} is ${solution[index]}.',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void autoNotes() {
    if (paused || won) return;
    snapshot();
    setState(() {
      final clean = [
        for (int i = 0; i < 81; i++)
          board[i] == solution[i] ? board[i] : 0
      ];
      for (int i = 0; i < 81; i++) {
        if (board[i] == 0) notes[i] = candidates(clean, i).toSet();
      }
    });
    saveGame();
  }

  Future<void> showStats() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cell,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * .86,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
            child: Column(
              children: [
                _sheetHandle(),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Your records',
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w800,
                          fontSize: 24,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: Icon(Icons.close, color: ink),
                    ),
                  ],
                ),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            _statCard('Games started', '$gamesStarted', Icons.play_circle_outline),
                            _statCard('Completed', '$gamesCompleted', Icons.emoji_events_outlined),
                            _statCard('Win rate', '${gamesStarted == 0 ? 0 : (gamesCompleted * 100 / gamesStarted).round()}%', Icons.trending_up),
                            _statCard('Lifetime points', '$totalScore', Icons.stars_rounded),
                            _statCard('Highest score', '$highScore', Icons.workspace_premium_outlined),
                            _statCard('Current streak', '$currentStreak', Icons.local_fire_department_outlined),
                            _statCard('Longest streak', '$longestStreak', Icons.bolt_outlined),
                            _statCard('Time in wins', formatTime(totalWinningSeconds), Icons.timer_outlined),
                            _statCard('Mistakes', '$totalMistakes', Icons.error_outline),
                            _statCard('Hints used', '$totalHints', Icons.lightbulb_outline),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Best times by difficulty',
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 17,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (int i = 0; i < levels.length; i++)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(levels[i], style: TextStyle(color: ink)),
                            subtitle: Text(
                              '${winsByLevel[i]} completed',
                              style: TextStyle(color: ink.withValues(alpha: .55)),
                            ),
                            trailing: Text(
                              bestTimes[i] == 0 ? '—' : formatTime(bestTimes[i]),
                              style: TextStyle(
                                color: accent,
                                fontWeight: FontWeight.w800,
                                fontSize: 17,
                              ),
                            ),
                          ),
                        const SizedBox(height: 8),
                        Text(
                          'Your statistics are stored on this device.',
                          style: TextStyle(
                            color: ink.withValues(alpha: .5),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statCard(String label, String value, IconData icon) => SizedBox(
        width: 145,
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: bg.withValues(alpha: .62),
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: ink.withValues(alpha: .07)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: secondary, size: 19),
              const SizedBox(height: 12),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w800,
                  fontSize: 21,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  color: ink.withValues(alpha: .58),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      );

  Future<void> showSettingsPanel({bool gameTools = false}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cell,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, refresh) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(sheetContext).size.height * .82,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
              child: Column(
                children: [
                  _sheetHandle(),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          gameTools ? 'Game settings' : 'Settings',
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w800,
                            fontSize: 24,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: Icon(Icons.close, color: ink),
                      ),
                    ],
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        if (gameTools) ...[
                          _panelSection('Gameplay tools'),
                          _panelAction(
                            paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                            paused ? 'Resume puzzle' : 'Pause puzzle',
                            paused ? 'Continue your current puzzle' : 'Pause the timer and hide the board',
                            () {
                              setState(() => paused = !paused);
                              saveGame();
                              Navigator.pop(sheetContext);
                            },
                          ),
                          _panelAction(
                            Icons.undo_rounded,
                            'Undo last move',
                            'Restore your previous board and score',
                            () {
                              Navigator.pop(sheetContext);
                              undo();
                            },
                          ),
                          SwitchListTile(
                            value: pencil,
                            activeColor: secondary,
                            title: Text('Notes mode', style: TextStyle(color: ink)),
                            subtitle: Text(
                              'Tap number keys to pencil in candidates',
                              style: TextStyle(color: ink.withValues(alpha: .55)),
                            ),
                            onChanged: (value) {
                              setState(() => pencil = value);
                              refresh(() {});
                            },
                          ),
                          _panelAction(
                            Icons.lightbulb_outline_rounded,
                            'Use a hint',
                            'Reveal one correct cell and apply a score cost',
                            () {
                              Navigator.pop(sheetContext);
                              hint();
                            },
                          ),
                          _panelAction(
                            Icons.auto_awesome_rounded,
                            'Auto-fill notes',
                            'Add possible numbers to every empty cell',
                            () {
                              Navigator.pop(sheetContext);
                              autoNotes();
                            },
                          ),
                          const SizedBox(height: 8),
                        ],
                        _panelSection('Game preferences'),
                        _settingSwitch(
                          'Highlight related cells',
                          'Shade the selected row, column and box',
                          highlightPeers,
                          (v) => highlightPeers = v,
                          refresh,
                        ),
                        _settingSwitch(
                          'Highlight matching numbers',
                          'Highlight every copy of the selected number',
                          highlightSame,
                          (v) => highlightSame = v,
                          refresh,
                        ),
                        _settingSwitch(
                          'Show timer',
                          'Display elapsed time during a puzzle',
                          showTimer,
                          (v) => showTimer = v,
                          refresh,
                        ),
                        _settingSwitch(
                          'Mark incorrect entries',
                          'Show entries that do not match the solution',
                          autoCheck,
                          (v) => autoCheck = v,
                          refresh,
                        ),
                        _settingSwitch(
                          'Haptic feedback',
                          'Small vibration when entering a number',
                          haptics,
                          (v) => haptics = v,
                          refresh,
                        ),
                        _settingSwitch(
                          'Smooth animations',
                          'Animate cell changes and completion effects',
                          motion,
                          (v) => motion = v,
                          refresh,
                        ),
                        _settingSwitch(
                          'Ambient background',
                          'Use the animated gradient background',
                          gradient,
                          (v) => gradient = v,
                          refresh,
                        ),
                        const SizedBox(height: 12),
                        _panelSection('Appearance'),
                        _panelAction(
                          Icons.palette_outlined,
                          'Theme studio',
                          'Choose the colors used across Sudoku Flow',
                          () {
                            Navigator.pop(sheetContext);
                            showThemeEditor();
                          },
                        ),
                        _panelAction(
                          Icons.bookmarks_outlined,
                          'Theme presets',
                          '${presets.length} saved preset${presets.length == 1 ? '' : 's'}',
                          () {
                            Navigator.pop(sheetContext);
                            showPresets();
                          },
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: TextButton(
                            onPressed: () {
                              setState(() {
                                highlightPeers = true;
                                highlightSame = true;
                                showTimer = true;
                                autoCheck = true;
                                haptics = true;
                                motion = true;
                                gradient = true;
                              });
                              saveSettings();
                              refresh(() {});
                            },
                            child: const Text('Restore default settings'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    saveSettings();
  }

  Widget _settingSwitch(
    String title,
    String subtitle,
    bool value,
    void Function(bool) assign,
    StateSetter refresh,
  ) =>
      SwitchListTile(
        value: value,
        activeColor: secondary,
        title: Text(title, style: TextStyle(color: ink)),
        subtitle: Text(
          subtitle,
          style: TextStyle(color: ink.withValues(alpha: .55), fontSize: 12),
        ),
        onChanged: (next) {
          setState(() => assign(next));
          saveSettings();
          refresh(() {});
        },
      );

  Widget _panelSection(String title) => Padding(
        padding: const EdgeInsets.only(top: 9, bottom: 5),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            title.toUpperCase(),
            style: TextStyle(
              letterSpacing: 1.2,
              color: secondary,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );

  Widget _panelAction(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback action,
  ) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(
          backgroundColor: bg,
          child: Icon(icon, color: secondary, size: 20),
        ),
        title: Text(title, style: TextStyle(color: ink)),
        subtitle: Text(
          subtitle,
          style: TextStyle(color: ink.withValues(alpha: .55), fontSize: 12),
        ),
        trailing: Icon(Icons.chevron_right, color: ink.withValues(alpha: .4)),
        onTap: action,
      );

  Future<void> showThemeEditor() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cell,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, refresh) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _sheetHandle(),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Theme studio',
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w800,
                            fontSize: 23,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: Icon(Icons.close, color: ink),
                      ),
                    ],
                  ),
                  for (final name in [
                    'Background',
                    'Primary',
                    'Secondary',
                    'Cells',
                    'Text',
                    'Accent',
                  ])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(name, style: TextStyle(color: ink)),
                      trailing: CircleAvatar(
                        radius: 15,
                        backgroundColor: colorFor(name),
                      ),
                      onTap: () async {
                        final result = await pickColor(colorFor(name));
                        if (result != null && mounted) {
                          setState(() => setColor(name, result));
                          saveSettings();
                          refresh(() {});
                        }
                      },
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            setState(() {
                              bg = const Color(0xff101426);
                              primary = const Color(0xff7965ed);
                              secondary = const Color(0xff35c8c2);
                              cell = const Color(0xff242b43);
                              ink = const Color(0xfff5f3ff);
                              accent = const Color(0xffefad69);
                            });
                            saveSettings();
                            refresh(() {});
                          },
                          icon: const Icon(Icons.restart_alt),
                          label: const Text('Reset colors'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            savePresetDialog();
                          },
                          icon: const Icon(Icons.bookmark_add_outlined),
                          label: const Text('Save preset'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color colorFor(String name) => switch (name) {
        'Background' => bg,
        'Primary' => primary,
        'Secondary' => secondary,
        'Cells' => cell,
        'Text' => ink,
        _ => accent,
      };

  void setColor(String name, Color value) {
    switch (name) {
      case 'Background':
        bg = value;
        break;
      case 'Primary':
        primary = value;
        break;
      case 'Secondary':
        secondary = value;
        break;
      case 'Cells':
        cell = value;
        break;
      case 'Text':
        ink = value;
        break;
      default:
        accent = value;
    }
  }

  Future<Color?> pickColor(Color initial) async {
    HSVColor hsv = HSVColor.fromColor(initial);
    return showDialog<Color>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => AlertDialog(
          title: const Text('Choose color'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 55,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: hsv.toColor(),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              for (final label in ['Hue', 'Saturation', 'Brightness']) ...[
                const SizedBox(height: 8),
                Text(label),
                Slider(
                  value: label == 'Hue'
                      ? hsv.hue
                      : label == 'Saturation'
                          ? hsv.saturation
                          : hsv.value,
                  max: label == 'Hue' ? 360 : 1,
                  activeColor: primary,
                  onChanged: (value) {
                    refresh(() {
                      hsv = label == 'Hue'
                          ? hsv.withHue(value)
                          : label == 'Saturation'
                              ? hsv.withSaturation(value)
                              : hsv.withValue(value);
                    });
                  },
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, hsv.toColor()),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> showPresets() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cell,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, refresh) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(sheetContext).size.height * .78,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                children: [
                  _sheetHandle(),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Theme presets',
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w800,
                            fontSize: 23,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: Icon(Icons.close, color: ink),
                      ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Save as many looks as you like and switch between them anytime.',
                      style: TextStyle(
                        color: ink.withValues(alpha: .58),
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () async {
                        final saved = await savePresetDialog();
                        if (saved) refresh(() {});
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('Save current look as a preset'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: presets.isEmpty
                        ? Center(
                            child: Text(
                              'No presets yet.\nCreate your first theme above.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: ink.withValues(alpha: .55),
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: presets.length,
                            separatorBuilder: (_, __) => Divider(
                              color: ink.withValues(alpha: .08),
                            ),
                            itemBuilder: (context, index) {
                              final preset = presets[index];
                              final colors =
                                  List<int>.from(preset['colors'] as List);
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final color in colors.take(4))
                                      Container(
                                        width: 13,
                                        height: 34,
                                        margin: const EdgeInsets.only(right: 3),
                                        decoration: BoxDecoration(
                                          color: Color(color),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                      ),
                                  ],
                                ),
                                title: Text(
                                  preset['name'] as String,
                                  style: TextStyle(
                                    color: ink,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  'Tap to apply',
                                  style: TextStyle(
                                    color: ink.withValues(alpha: .5),
                                    fontSize: 12,
                                  ),
                                ),
                                onTap: () {
                                  setState(() => _applyThemeMap(preset));
                                  saveSettings();
                                  Navigator.pop(sheetContext);
                                },
                                trailing: PopupMenuButton<String>(
                                  icon: Icon(
                                    Icons.more_horiz,
                                    color: ink.withValues(alpha: .7),
                                  ),
                                  onSelected: (action) async {
                                    if (action == 'rename') {
                                      final name = await _askPresetName(
                                        initial: preset['name'] as String,
                                      );
                                      if (name != null && name.trim().isNotEmpty) {
                                        setState(() {
                                          preset['name'] = name.trim();
                                        });
                                        savePresets();
                                        refresh(() {});
                                      }
                                    } else if (action == 'delete') {
                                      setState(() => presets.removeAt(index));
                                      savePresets();
                                      refresh(() {});
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'rename',
                                      child: Text('Rename'),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Delete'),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<bool> savePresetDialog() async {
    final name = await _askPresetName();
    if (name == null || name.trim().isEmpty || !mounted) return false;
    final theme = _themeMap();
    setState(() {
      presets.add({
        'id': DateTime.now().microsecondsSinceEpoch.toString(),
        'name': name.trim(),
        ...theme,
      });
    });
    savePresets();
    return true;
  }

  Future<String?> _askPresetName({String initial = ''}) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(initial.isEmpty ? 'Name this preset' : 'Rename preset'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 28,
          decoration: const InputDecoration(
            hintText: 'e.g. Midnight teal',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Widget _sheetHandle() => Container(
        width: 42,
        height: 4,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: ink.withValues(alpha: .25),
          borderRadius: BorderRadius.circular(20),
        ),
      );

  Widget _brandMark({double size = 54}) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .32),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [primary, secondary],
          ),
          boxShadow: [
            BoxShadow(
              color: primary.withValues(alpha: .25),
              blurRadius: 24,
              offset: const Offset(0, 8),
            )
          ],
        ),
        child: Icon(
          Icons.grid_4x4_rounded,
          color: Colors.white,
          size: size * .56,
        ),
      );

  Widget homeScreen() => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _brandMark(),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SUDOKU FLOW',
                        style: TextStyle(
                          color: ink,
                          fontSize: 23,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.1,
                        ),
                      ),
                      Text(
                        'Find your rhythm.',
                        style: TextStyle(
                          color: ink.withValues(alpha: .57),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Settings',
                  onPressed: () => showSettingsPanel(),
                  icon: Icon(Icons.settings_outlined, color: ink, size: 25),
                ),
              ],
            ),
            const SizedBox(height: 34),
            Text(
              'Ready for a\nlittle clarity?',
              style: TextStyle(
                color: ink,
                fontSize: 35,
                height: 1.12,
                fontWeight: FontWeight.w800,
                letterSpacing: -.8,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'A calm space to focus, solve and flow.',
              style: TextStyle(color: ink.withValues(alpha: .58), fontSize: 15),
            ),
            const SizedBox(height: 28),
            if (hasSavedGame)
              _homePrimaryCard(
                icon: Icons.play_arrow_rounded,
                title: 'Resume game',
                subtitle: '${levels[level]}  ·  ${formatTime(seconds)} elapsed',
                buttonText: 'CONTINUE',
                onTap: resumeGame,
              )
            else
              _homePrimaryCard(
                icon: Icons.add_rounded,
                title: 'Start a new game',
                subtitle: 'Choose a difficulty and begin a fresh puzzle.',
                buttonText: 'NEW GAME',
                onTap: chooseLevel,
              ),
            const SizedBox(height: 15),
            if (hasSavedGame)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: chooseLevel,
                  icon: const Icon(Icons.add),
                  label: const Text('Start a new game instead'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ink,
                    side: BorderSide(color: ink.withValues(alpha: .2)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: _homeAction(
                    Icons.insights_rounded,
                    'Statistics',
                    '$gamesCompleted completed',
                    showStats,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _homeAction(
                    Icons.palette_outlined,
                    'Theme presets',
                    '${presets.length} saved looks',
                    showPresets,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(17),
              decoration: BoxDecoration(
                color: cell.withValues(alpha: .78),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: ink.withValues(alpha: .07)),
              ),
              child: Row(
                children: [
                  Icon(Icons.emoji_events_outlined, color: accent, size: 25),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PERSONAL BEST',
                          style: TextStyle(
                            color: ink.withValues(alpha: .5),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '$highScore points  ·  $longestStreak best streak',
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.auto_awesome, color: secondary, size: 18),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Center(
              child: Text(
                'PLAY OFFLINE  ·  SAVE YOUR PROGRESS',
                style: TextStyle(
                  color: ink.withValues(alpha: .35),
                  fontSize: 10,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _homePrimaryCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required String buttonText,
    required VoidCallback onTap,
  }) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(25),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              primary.withValues(alpha: .35),
              cell.withValues(alpha: .95),
            ],
          ),
          border: Border.all(color: primary.withValues(alpha: .35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: secondary, size: 29),
            const SizedBox(height: 18),
            Text(
              title,
              style: TextStyle(
                color: ink,
                fontSize: 23,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              subtitle,
              style: TextStyle(
                color: ink.withValues(alpha: .58),
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 19),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                child: Text(
                  buttonText,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _homeAction(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) =>
      Material(
        color: cell.withValues(alpha: .8),
        borderRadius: BorderRadius.circular(19),
        child: InkWell(
          borderRadius: BorderRadius.circular(19),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: secondary, size: 24),
                const SizedBox(height: 15),
                Text(
                  title,
                  style: TextStyle(
                    color: ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: ink.withValues(alpha: .52),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget gameScreen() => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 22),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Home',
                  onPressed: goHome,
                  icon: Icon(Icons.arrow_back_rounded, color: ink),
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Sudoku Flow',
                        style: TextStyle(
                          color: ink,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        levels[level],
                        style: TextStyle(
                          color: secondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Game settings and tools',
                  onPressed: () => showSettingsPanel(gameTools: true),
                  icon: Icon(Icons.tune_rounded, color: ink, size: 25),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                _gameMetric(
                  'TIME',
                  showTimer ? formatTime(seconds) : '••:••',
                  Icons.timer_outlined,
                ),
                const SizedBox(width: 8),
                _gameMetric('SCORE', '$score', Icons.stars_rounded),
                const SizedBox(width: 8),
                _gameMetric('ERRORS', '$mistakes', Icons.error_outline),
              ],
            ),
            if (pencil)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'NOTES MODE  ·  choose a cell, then tap a number',
                  style: TextStyle(
                    color: secondary,
                    fontSize: 10,
                    letterSpacing: .8,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: paused
                    ? ColoredBox(
                        color: cell,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.pause_circle_outline,
                                  color: secondary, size: 48),
                              const SizedBox(height: 8),
                              Text(
                                'Paused',
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : GridView.builder(
                        physics: const NeverScrollableScrollPhysics(),
                        padding: EdgeInsets.zero,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 9,
                        ),
                        itemCount: 81,
                        itemBuilder: (_, index) => boardCell(index),
                      ),
              ),
            ),
            const SizedBox(height: 15),
            _numberRow([1, 2, 3, 4, 5]),
            const SizedBox(height: 8),
            _numberRow([6, 7, 8, 9, 0]),
            if (paused)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: FilledButton.icon(
                  onPressed: () {
                    setState(() => paused = false);
                    saveGame();
                  },
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Resume puzzle'),
                ),
              ),
          ],
        ),
      );

  Widget _gameMetric(String label, String value, IconData icon) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: cell.withValues(alpha: .82),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Row(
            children: [
              Icon(icon, size: 15, color: secondary),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: ink.withValues(alpha: .45),
                        fontSize: 8,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: Text(
                          value,
                          key: ValueKey(value),
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _numberRow(List<int> numbers) => Row(
        children: [
          for (final number in numbers)
            Expanded(
              child: Center(
                child: SizedBox(
                  width: 55,
                  height: 55,
                  child: Material(
                    color: number == 0
                        ? accent.withValues(alpha: .18)
                        : primary.withValues(alpha: .92),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: paused || won
                          ? null
                          : () => enter(number),
                      child: Center(
                        child: number == 0
                            ? Icon(
                                Icons.close_rounded,
                                color: accent,
                                size: 26,
                              )
                            : Text(
                                '$number',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );

  Widget boardCell(int index) {
    final number = board[index];
    final fixed = clues[index] != 0;
    final isSelected = index == selected;
    final selectedNumber = selected >= 0 ? board[selected] : 0;
    final related = selected >= 0 &&
        ((highlightPeers && peer(index, selected)) ||
            (highlightSame && number != 0 && number == selectedNumber));
    final wrong = autoCheck && number != 0 && number != solution[index];
    final flashing = flashingCells.contains(index);

    Color background = cell;
    if (related) background = Color.lerp(cell, secondary, .16)!;
    if (number != 0 && number == selectedNumber && highlightSame) {
      background = Color.lerp(cell, primary, .28)!;
    }
    if (flashing) background = Color.lerp(cell, accent, .5)!;
    if (wrong) background = Color.lerp(cell, Colors.red, .35)!;
    if (isSelected) background = primary;

    final thickRight = index % 9 == 2 || index % 9 == 5 || index % 9 == 8;
    final thickBottom = index ~/ 9 == 2 || index ~/ 9 == 5 || index ~/ 9 == 8;

    return Semantics(
      label:
          'Row ${index ~/ 9 + 1}, column ${index % 9 + 1}, ${number == 0 ? 'empty' : number}',
      button: true,
      child: GestureDetector(
        onTap: () {
          if (!paused && !won) {
            setState(() => selected = index);
          }
        },
        child: AnimatedContainer(
          duration: Duration(milliseconds: motion ? 210 : 0),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: background,
            boxShadow: flashing
                ? [
                    BoxShadow(
                      color: accent.withValues(alpha: .48),
                      blurRadius: 8,
                      spreadRadius: 1,
                    )
                  ]
                : null,
            border: Border(
              right: BorderSide(
                color: thickRight
                    ? secondary.withValues(alpha: .9)
                    : ink.withValues(alpha: .13),
                width: thickRight ? 1.8 : .5,
              ),
              bottom: BorderSide(
                color: thickBottom
                    ? secondary.withValues(alpha: .9)
                    : ink.withValues(alpha: .13),
                width: thickBottom ? 1.8 : .5,
              ),
            ),
          ),
          child: Center(
            child: number != 0
                ? TweenAnimationBuilder<double>(
                    key: ValueKey('$index-$number-$flashVersion'),
                    tween: Tween(
                      begin: motion && flashing ? .72 : .88,
                      end: 1,
                    ),
                    duration: Duration(milliseconds: motion ? 280 : 0),
                    curve: Curves.easeOutBack,
                    builder: (context, scale, child) =>
                        Transform.scale(scale: scale, child: child),
                    child: FittedBox(
                      child: Text(
                        '$number',
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight:
                              fixed ? FontWeight.w800 : FontWeight.w600,
                          color: wrong
                              ? Colors.redAccent
                              : fixed
                                  ? ink
                                  : isSelected
                                      ? Colors.white
                                      : secondary,
                        ),
                      ),
                    ),
                  )
                : _notesGrid(index),
          ),
        ),
      ),
    );
  }

  Widget _notesGrid(int index) => GridView.count(
        crossAxisCount: 3,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          for (int number = 1; number <= 9; number++)
            Center(
              child: Text(
                notes[index].contains(number) ? '$number' : '',
                style: TextStyle(
                  color: ink.withValues(alpha: .78),
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    if (!ready) {
      return Scaffold(
        backgroundColor: bg,
        body: Center(child: CircularProgressIndicator(color: secondary)),
      );
    }

    return WillPopScope(
      onWillPop: () async {
        if (inGame) {
          goHome();
          return false;
        }
        return true;
      },
      child: Scaffold(
        backgroundColor: bg,
        body: FlowBackdrop(
          bg: bg,
          primary: primary,
          secondary: secondary,
          accent: accent,
          gradient: gradient,
          motion: motion,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: inGame ? gameScreen() : homeScreen(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FlowBackdrop extends StatefulWidget {
  final Color bg;
  final Color primary;
  final Color secondary;
  final Color accent;
  final bool gradient;
  final bool motion;
  final Widget child;

  const FlowBackdrop({
    super.key,
    required this.bg,
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.gradient,
    required this.motion,
    required this.child,
  });

  @override
  State<FlowBackdrop> createState() => _FlowBackdropState();
}

class _FlowBackdropState extends State<FlowBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController clock;

  @override
  void initState() {
    super.initState();
    clock = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );
    if (widget.motion && widget.gradient) clock.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    syncMotion();
  }

  @override
  void didUpdateWidget(covariant FlowBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    syncMotion();
  }

  void syncMotion() {
    final enabled = widget.motion &&
        widget.gradient &&
        !MediaQuery.disableAnimationsOf(context);
    if (enabled && !clock.isAnimating) clock.repeat();
    if (!enabled && clock.isAnimating) clock.stop();
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: FlowPaint(
                clock,
                widget.bg,
                widget.primary,
                widget.secondary,
                widget.accent,
                widget.gradient,
              ),
            ),
          ),
          widget.child,
        ],
      );
}

class FlowPaint extends CustomPainter {
  final Animation<double> clock;
  final Color bg;
  final Color primary;
  final Color secondary;
  final Color accent;
  final bool gradient;

  FlowPaint(
    this.clock,
    this.bg,
    this.primary,
    this.secondary,
    this.accent,
    this.gradient,
  ) : super(repaint: clock);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = bg);
    if (!gradient) return;

    final t = clock.value * 2 * pi;
    final w = size.width;
    final h = size.height;

    void glow(Offset center, double radius, Color color, double opacity) {
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: opacity),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawRect(rect, paint);
    }

    final radius = max(w, h) * .75;
    glow(
      Offset(w * (.15 + .13 * sin(t)), h * (.18 + .10 * cos(t))),
      radius,
      primary,
      .42,
    );
    glow(
      Offset(w * (.92 + .10 * cos(t)), h * (.70 + .14 * sin(t))),
      radius * .8,
      secondary,
      .22,
    );
    glow(
      Offset(w * (.25 + .15 * cos(t)), h * (.94 + .05 * sin(t))),
      radius * .55,
      accent,
      .12,
    );
  }

  @override
  bool shouldRepaint(covariant FlowPaint oldDelegate) =>
      bg != oldDelegate.bg ||
      primary != oldDelegate.primary ||
      secondary != oldDelegate.secondary ||
      accent != oldDelegate.accent ||
      gradient != oldDelegate.gradient;
}

class _ConfettiPainter extends CustomPainter {
  final double progress;
  final Color primary;
  final Color secondary;
  final Color accent;

  _ConfettiPainter(
    this.progress,
    this.primary,
    this.secondary,
    this.accent,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final colors = [primary, secondary, accent, Colors.white];
    final paint = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < 34; i++) {
      final seed = i * 37.0;
      final x = (seed * 17 % 100) / 100 * size.width;
      final startY = -8 + (seed % 28);
      final y = startY + progress * (size.height + 24) * (0.65 + (i % 5) * .09);
      paint.color = colors[i % colors.length].withValues(
        alpha: (1 - progress * .55).clamp(0.0, 1.0),
      );
      canvas.save();
      canvas.translate(x + sin(progress * 8 + i) * 7, y);
      canvas.rotate(progress * 7 + i);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: 5 + i % 4,
            height: 3 + i % 3,
          ),
          const Radius.circular(1),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) =>
      progress != oldDelegate.progress;
}
