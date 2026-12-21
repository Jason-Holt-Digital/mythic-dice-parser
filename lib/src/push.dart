import 'package:mythic_dice_parser/src/dice_roller.dart';
import 'package:mythic_dice_parser/src/push_lock.dart';
import 'package:mythic_dice_parser/src/roll_step.dart';
import 'package:mythic_dice_parser/src/roll_summary.dart';
import 'package:mythic_dice_parser/src/rolled_die.dart';

/// The step a push runs. It keeps the dice an earlier push locked and those
/// [lockWhere] picks, and re-rolls the others. Without [lockWhere], the die's
/// `@lock=` rule picks, and a die without one is kept when it is a (critical)
/// success.
DieActionChooser _pushActions(bool Function(RolledDie)? lockWhere) =>
    (_, die) =>
        die.locked ||
            (lockWhere ?? (die.pushLock ?? PushLock.successes).locks)(die)
        ? DieAction.keep
        : DieAction.reroll;

/// The dice of [summary] that [reroll] would re-roll with the same
/// [lockWhere], in result order.
///
/// Use it to tell whether a roll can be pushed at all, or to roll the
/// replacement dice elsewhere (physical dice, a 3D dice engine) before
/// feeding them to [reroll] through a `PreRolledDiceRoller`.
List<RolledDie> rerollableDice(
  RollSummary summary, {
  bool Function(RolledDie)? lockWhere,
}) => diceToRoll(summary, _pushActions(lockWhere));

/// Re-roll unlocked dice from a previous [RollSummary].
///
/// [lockWhere] determines which dice to lock (true = lock, false = re-roll).
/// Without it, the formula's `@lock=` tags decide (see [PushLock]): each die
/// follows the rule of the innermost tagged group around it, and a die with
/// no rule is locked when it is a success or critical success.
/// Locked dice appear in the new result unchanged, with `locked: true`.
/// Unlocked dice are re-rolled using [roller], one new die in each die's
/// place. `singleVal` and `totaled` dice are auto-locked (constants like
/// +3). Both sides of a subtraction are re-rolled: a new die in the place
/// of a subtracted die is scored by the face it rolled, then subtracted.
///
/// Each new die is scored by the count operators (`#s`, `#f`, `#cs`, `#cf`)
/// that looked at the die it replaces, and carries those rules on (see
/// [RolledDie.scoreRules]), so a second push scores its new dice the same
/// way. Two pools score by their own rules: in `(2d6#s6) + (2d6#s>=5)` a
/// new 5 is a success only in the second pool.
///
/// Only scoring is re-applied. Operators that change the dice (clamp,
/// drop/keep, explode, compound, reroll, sort) are not run again: a new die
/// keeps the face it rolled, takes the place of a kept die, and does not
/// explode.
///
/// A push is a preset of the step [applyActions] runs: it keeps and locks the
/// dice described above, re-rolls the others, and counts as one push.
///
/// Can be called multiple times on successive results (multi-push). The
/// new summary's `pushCount` is one more than [summary]'s; it keeps the
/// formula's `pushLimit`, which this function does not enforce.
///
/// Returns a new [RollSummary] — does NOT mutate the original.
Future<RollSummary> reroll(
  RollSummary summary, {
  required DiceRoller roller,
  bool Function(RolledDie)? lockWhere,
}) => runStep(summary, _pushActions(lockWhere), roller: roller, push: true);
