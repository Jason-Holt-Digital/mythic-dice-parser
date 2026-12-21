import 'package:logging/logging.dart';
import 'package:mythic_dice_parser/src/dice_roller.dart';
import 'package:mythic_dice_parser/src/enums.dart';
import 'package:mythic_dice_parser/src/named_dice_check.dart';
import 'package:mythic_dice_parser/src/named_die.dart';
import 'package:mythic_dice_parser/src/parser.dart';
import 'package:mythic_dice_parser/src/roll_result.dart';
import 'package:mythic_dice_parser/src/roll_summary.dart';
import 'package:mythic_dice_parser/src/stats.dart';
import 'package:petitparser/petitparser.dart';

/// An abstract expression that can be evaluated.
abstract class DiceExpression {
  /// Logger for dice expression evaluation.
  static final exprLogger = Logger('DiceExpression');

  /// Callbacks invoked for each [RollResult] during evaluation.
  static List<void Function(RollResult)> listeners = [defaultListener];

  /// Callbacks invoked for each [RollSummary] after evaluation.
  static List<void Function(RollSummary)> summaryListeners = [];

  /// Registers a listener for individual roll results.
  static void registerListener(void Function(RollResult rollResult) callback) {
    listeners.add(callback);
  }

  /// Registers a listener for roll summaries.
  static void registerSummaryListener(
    void Function(RollSummary rollSummary) callback,
  ) {
    summaryListeners.add(callback);
  }

  /// Removes all roll-result listeners.
  static void clearListeners() {
    listeners.clear();
  }

  /// Removes all summary listeners.
  static void clearSummaryListeners() {
    summaryListeners.clear();
  }

  /// Recursively walks the result tree and fires listeners.
  static void callListeners(
    RollResult? rr, {
    void Function(RollResult rr) onRoll = noopListener,
  }) {
    if (rr == null || rr.opType == OpType.value) return;
    callListeners(rr.left, onRoll: onRoll);
    callListeners(rr.right, onRoll: onRoll);
    for (final cb in listeners) {
      cb(rr);
    }
    onRoll(rr);
  }

  /// No-op roll-result listener used as default.
  static void noopListener(RollResult rollResult) {}

  /// No-op summary listener used as default.
  static void noopSummaryListener(RollSummary rollResult) {}

  /// Default listener that logs the result at `fine` level.
  static void defaultListener(RollResult rollResult) {
    exprLogger.fine(() => '$rollResult');
  }

  /// Parse the given input into a DiceExpression
  ///
  /// [dice] are the dice the formula can roll by name:
  ///
  /// ```dart
  /// DiceExpression.create(
  ///   '4dfate',
  ///   dice: [NamedDie.numbers('fate', [-1, -1, 0, 0, 1, 1])],
  /// );
  /// ```
  ///
  /// The formula takes the whole word after `d` as the name, so a die `ring`
  /// and a die `ringtwo` do not get in each other's way, and an operator that
  /// starts with a letter needs a space: `4dfate kh`.
  ///
  /// Throws [FormatException] if invalid, also when no die has a name the
  /// formula uses, or when an operator cannot work with the faces of a die.
  /// Throws [ArgumentError] when two [dice] have the same name.
  static DiceExpression create(
    String input, {
    DiceRoller? roller,
    Iterable<NamedDie> dice = const [],
  }) {
    final diceByName = <String, NamedDie>{};
    for (final die in dice) {
      if (diceByName.containsKey(die.name)) {
        throw ArgumentError.value(die.name, 'dice', 'Two dice have the name');
      }
      diceByName[die.name] = die;
    }
    final builder = parserBuilder(DiceResultRoller(roller), diceByName);
    final result = builder.parse(input);
    if (result is Failure) {
      throw FormatException(
        'Error parsing dice expression',
        input,
        result.position,
      );
    }
    checkNamedDice(result.value);
    return result.value;
  }

  /// Each DiceExpression operation is callable.
  ///
  /// When the parsed string is invoked, this is the method used.
  Future<RollResult> call();

  /// Rolls the dice expression
  ///
  /// Throws [FormatException]
  Future<RollSummary> roll({
    void Function(RollResult rollResult) onRoll = noopListener,
    void Function(RollSummary rollSummary) onSummary = noopSummaryListener,
  }) async {
    final rollResult = await this();

    callListeners(rollResult, onRoll: onRoll);

    final summary = RollSummary(detailedResults: rollResult);
    for (final cb in summaryListeners) {
      cb(summary);
    }
    onSummary(summary);
    return summary;
  }

  /// Lazy iterable of rolling [num] times. Results returned as stream.
  ///
  /// Throws [FormatException]
  Stream<RollSummary> rollN(int num) async* {
    for (var i = 0; i < num; i++) {
      yield await roll();
    }
  }

  /// Performs [num] rolls and outputs stats (stddev, mean, min/max, and a histogram)
  ///
  /// Throws [FormatException]
  Future<Map<String, dynamic>> stats({int num = 1000}) async {
    final stats = StatsCollector();

    await for (final r in rollN(num)) {
      stats.update(r.total);
    }
    return stats.toJson();
  }
}
