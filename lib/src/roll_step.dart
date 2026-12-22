import 'package:mythic_dice_parser/src/dice_roller.dart';
import 'package:mythic_dice_parser/src/enums.dart';
import 'package:mythic_dice_parser/src/roll_result.dart';
import 'package:mythic_dice_parser/src/roll_summary.dart';
import 'package:mythic_dice_parser/src/rolled_die.dart';

/// What a player does with one die after seeing the roll.
enum DieAction {
  /// The die stays in the results as it is.
  keep,

  /// The die moves to the discarded dice.
  drop,

  /// The die moves to the discarded dice and a new one takes its place.
  reroll,

  /// The die stays, marked `exploded`, and a new one marked `explosion`
  /// follows it.
  rollAnother,
}

/// Chooses the action for [die], which is at [index] in the results.
typedef DieActionChooser = DieAction Function(int index, RolledDie die);

/// Applies one [DieAction] to each die of [summary] and returns the outcome
/// as a new [RollSummary]. [summary] does not change, so an app can undo the
/// step by going back to it.
///
/// [actionFor] is called for each die in [RollSummary.results] with its
/// index there. To act on dice the player picked, use the index and not the
/// die: two dice of the same kind that show 1 are equal, so
/// `die == picked` matches both. The index is not the order in which the
/// dice were rolled: `4d10#s>=6` that rolls 2, 7, 3, 4 has the results
/// 7, 2, 3, 4, because a count operator moves the dice it matches to the
/// front.
///
/// Constants (`singleVal` and `totaled` dice, like the `+4` of `5d10+4`)
/// always stay, and [actionFor] is not called for them.
///
/// A new die is of the same kind as the die it comes from. It gets that
/// die's group, scoring rules (see [RolledDie.scoreRules]) and `@lock=`
/// rule, and is subtracted when that die is. Operators that change dice
/// (clamp, keep, drop, explode, compound, reroll, sort) are not run on it.
///
/// [roller] is asked for one die at a time, for the dice and in the order
/// that [diceToRoll] lists. It defaults to an [RNGRoller], as in
/// `DiceExpression.create`.
///
/// Steps and pushes can follow each other in any order. A step does not
/// change `pushCount` or lock dice. Its node in the result tree has the
/// expression of [summary] with `(choice)` after it, and the type
/// [OpType.reroll] when it re-rolled a die, otherwise [OpType.explode] when it
/// rolled another, otherwise [OpType.drop].
Future<RollSummary> applyActions(
  RollSummary summary,
  DieActionChooser actionFor, {
  DiceRoller? roller,
}) => runStep(summary, actionFor, roller: roller);

/// The dice of [summary] for which [applyActions] with the same [actionFor]
/// rolls a new die, in the order it asks its roller for them.
///
/// Use it to tell a player which dice to pick up, or to collect the values
/// for a [PreRolledDiceRoller]. Each die needs one value, except a D66,
/// which needs two d6 values: the tens, then the ones.
List<RolledDie> diceToRoll(RollSummary summary, DieActionChooser actionFor) {
  final actions = _actions(summary, actionFor);
  return [
    for (final (index, die) in summary.results.indexed)
      if (actions[index] case DieAction.reroll || DieAction.rollAnother) die,
  ];
}

/// Runs [applyActions]. A [push] also locks the dice it keeps and adds 1 to
/// `pushCount`.
Future<RollSummary> runStep(
  RollSummary summary,
  DieActionChooser actionFor, {
  DiceRoller? roller,
  bool push = false,
}) async {
  // Chosen before the first die is rolled: the player's selection can change
  // while the roller waits for a die.
  final actions = _actions(summary, actionFor);
  final diceRoller = DiceResultRoller(roller);
  final results = <RolledDie>[];
  final discarded = [...summary.discarded];

  for (final (index, die) in summary.results.indexed) {
    switch (actions[index]) {
      case DieAction.keep:
        results.add(push ? RolledDie.copyWith(die, locked: true) : die);
      case DieAction.drop:
        discarded.add(RolledDie.discard(die));
      case DieAction.reroll:
        discarded.add(RolledDie.discard(die));
        results.add(await _rollLike(die, diceRoller));
      case DieAction.rollAnother:
        final another = await _rollLike(die, diceRoller);
        results
          ..add(RolledDie.copyWith(die, exploded: true))
          ..add(RolledDie.copyWith(another, explosion: true));
    }
  }

  return RollSummary(
    detailedResults: RollResult(
      expression: '${summary.expression} (${push ? 'push' : 'choice'})',
      opType: push || actions.contains(DieAction.reroll)
          ? OpType.reroll
          : actions.contains(DieAction.rollAnother)
          ? OpType.explode
          : OpType.drop,
      results: results,
      discarded: discarded,
      left: summary.detailedResults,
      tags: summary.detailedResults.tags,
    ),
    pushCount: summary.pushCount + (push ? 1 : 0),
  );
}

/// The action for each die of [summary], in result order.
List<DieAction> _actions(RollSummary summary, DieActionChooser actionFor) => [
  for (final (index, die) in summary.results.indexed)
    if (die.dieType == DieType.singleVal || die.totaled)
      DieAction.keep
    else
      actionFor(index, die),
];

/// Rolls a new die like [die]: in its group, scored by its rules, with its
/// `@lock=` rule, and subtracted when [die] is.
Future<RolledDie> _rollLike(RolledDie die, DiceResultRoller roller) async {
  final rolled = (await roller.reroll(die)).results.single;
  final scored = die.scoreRules.fold(
    RolledDie.copyWith(
      rolled,
      groupLabel: die.groupLabel,
      scoreRules: die.scoreRules,
      pushLock: die.pushLock,
    ),
    (newDie, rule) => rule.score(newDie),
  );
  return die.subtracted
      ? RolledDie.copyWith(scored, result: -scored.result, subtracted: true)
      : scored;
}
