# mythic_dice_parser
[![Dart](https://github.com/Jason-Holt-Digital/mythic-dice-parser/actions/workflows/dart.yml/badge.svg)](https://github.com/Jason-Holt-Digital/mythic-dice-parser/actions/workflows/dart.yml)
[![Contributor Covenant](https://img.shields.io/badge/Contributor%20Covenant-2.1-4baaaa.svg)](CODE_OF_CONDUCT.md)
[![style: very good analysis](https://img.shields.io/badge/style-very_good_analysis-B22C89.svg)](https://pub.dev/packages/very_good_analysis)

A Dart library for parsing and rolling dice notation (`2d6+4`). Supports advantage/disadvantage, counting
successes/failures, exploding, compounding, labeled pools, pushes, custom dice with symbols, and other variations.

It started as a fork of [dart-dice-parser](https://github.com/Adventuresmith/dart-dice-parser) by Steve Christensen.

# Using it in an app

The package is not on pub.dev. Add it to `pubspec.yaml` from git, with a release tag or a commit as `ref`:

```yaml
dependencies:
  mythic_dice_parser:
    git:
      url: https://github.com/Jason-Holt-Digital/mythic-dice-parser.git
      ref: <release tag or commit>
```

A new release reaches the app only when you change `ref`.

# Development setup

## Requirements

* A stable Dart SDK that satisfies the `pubspec.yaml` constraint (`>=3.14.0 <4.0.0`), available on your `PATH`.

No environment variables, credentials, databases, or local services are needed to run the examples or the VM tests.

## Fresh clone

```bash
git clone https://github.com/Jason-Holt-Digital/mythic-dice-parser.git
cd mythic-dice-parser
dart pub upgrade --no-precompile
dart run example/main.dart -r 42 '2d6+4'
```

`dart pub upgrade --no-precompile` resolves the dependencies. This is a library with no build step or server, so the last command runs the example CLI to confirm the setup works. The `-r 42` option seeds the random number generator so the roll repeats.

## Local verification

Run these from the repository root. They are the same checks CI runs on the Dart VM:

```bash
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos .
dart test --platform vm
```

The format command only checks formatting and does not change files. Run `dart format .` to apply fixes.

For a quick check of a single test instead of the full suite:

```bash
dart test --platform vm test/dart_dice_parser_test.dart --plain-name 'arithmetic addition - 1+20'
```

CI also runs the tests on Chrome (`dart test --platform chrome`). The VM checks above need no browser.

# Example

```dart
import 'dart:io';

import 'package:mythic_dice_parser/mythic_dice_parser.dart';

Future<void> main() async {
  // Create a roller for D20 advantage (roll 2d20, keep highest).
  final d20adv = DiceExpression.create('2d20 kh');

  stdout.writeln(await d20adv.roll());
  // outputs, for example:
  //  ((2d20) kh ) ===> RollSummary(total: 16, results: [16(d20)], discarded: [4(d20⛔︎)])

  stdout.writeln(await d20adv.roll());
  // outputs, for example:
  //  ((2d20) kh ) ===> RollSummary(total: 19, results: [19(d20)], discarded: [13(d20⛔︎)])
}
```

# Dice Notation

## Examples:

* `2d20 #cf #cs`
  * roll 2d20, result will include counts of critical successes (20) and failures (1)

* advantage
    * `2d20-L` -- drop lowest 
    * `2d20k`, `2d20kh` -- keep highest
* disadvantage
    * `2d20-H` -- drop highest
    * `2d20kl` -- keep lowest
* `(2d10+3d20)-L3` -- roll 2d10 and 3d20, combine the two results lists, and drop lowest 3 results
* `20d10-<3->8#` -- roll 20 d10, drop any less than 3 or greater than 8 and count the number of remaining dice


## Supported notation

* `2d6` -- roll `2` dice of `6` sides
* special dice variations:
  * `4dF` -- roll `4` fudge dice (sides: `[-1, -1, 0, 0, 1, 1]`)
  * `1d%` -- roll `1` percentile dice (equivalent to `1d100`)
  * `1D66` -- roll `1` D66, aka `1d6*10 + 1d6` 
    * **_NOTE_**: you _must_ use uppercase `D66`, lowercase `d66` will be interpreted as a 66-sided die
  * `2d[2,3,5,7]` -- roll 2 dice with values `[2,3,5,7]`
  
* exploding dice
  * `4d6!` -- roll `4` `6`-sided dice, explode if max (`6`) is rolled (re-roll and include in results)
    * `4d6 !=5` or `4d6!5` -- explode a roll if equal to 5 
    * `4d6 !>=4` - explode if >= 4
    * `4d6 !<=2` - explode if <=2
    * `4d6 !>5` - explode if > 5
    * `4d6 !<2` - explode if <2
    * To explode only once, use syntax `!o` 
      * `4d6 !o<5`
    * `2dskill !"explosive"` -- explode every die that shows the symbol `explosive`, see [Exploding on a symbol](#exploding-on-a-symbol)
* compounding dice (Shadowrun, L5R, etc). Similar to exploding, but the additional rolls for each
  dice are added together as a single "roll". The original roll is replaced by the sum of it and any additional rolls.
  * `5d6 !!` -- roll `5` `6`-sided dice, compound
    * `5d6 !!=5` or `5d6!!5` -- compound a roll if equal to 5 
    * `5d6 !!>=4` - compound if >= 4
    * `5d6 !!<=4` - compound if <= 4
    * `5d6 !!>5` - compound if > 5
    * `5d6 !!<3` - compound if < 3
    * To compound only once, use syntax `!!o` 
      * `5d6 !!o<2`
* penetrating dice. Similar to compounding, but each additional roll counts for 1 less.
  * `1d6p` -- roll `1` `6`-sided die, roll again on a 6 and add the new roll minus 1. Rolling 6, 6, 2 gives 6 + 5 + 1 = 12
  * `1d6p4` -- the same, but the additional rolls are `4`-sided dice
* re-rolling dice:
  * `4d4 r2` -- roll 4d4, re-roll any result = 2
  * `4d4 r=2` -- roll 4d4, re-roll any result = 2
  * `4d4 r<=2` -- roll 4d4, re-roll any <= 2
  * `4d4 r>=3` -- roll 4d4, re-roll any >= 3
  * `4d4 r<2` -- roll 4d4, re-roll any < 2
  * `4d4 r>3` -- roll 4d4, re-roll any > 3
  * To reroll only once, use syntax `ro` 
    * `4d4 ro<2`
* keeping dice:
  * `3d20 k 2` -- roll 3d20, keep 2 highest
  * `3d20 kh 2` -- roll 3d20, keep 2 highest
  * `3d20 kl 2` -- roll 3d20, keep 2 lowest
* dropping dice:
  * `4d6 -H` -- roll 4d6, drop 1 highest
  * `4d6 -L` -- roll 4d6, drop 1 lowest
  * `4d6 -H2` -- roll 4d6, drop 2 highest
  * `4d6 -L2` -- roll 4d6, drop 2 lowest
  * `4d6 ->5` -- roll 4d6, drop any results > 5
  * `4d6 -<2` -- roll 4d6, drop any results < 2
  * `4d6 ->=5` -- roll 4d6, drop any results >= 5
  * `4d6 -<=2` -- roll 4d6, drop any results <= 2
  * `4d6 -=1` -- roll 4d6, drop any results equal to 1
  * NOTE: the drop operators have higher precedence than
    the arithmetic operators; `4d10-L2+2` is equivalent to `(4d10-L2)+2`
  * NOTE: drop is not subtraction. 
    * `4d6 - 3` -- roll 4d6, subtract 3
    * `4d6 - 2d6` -- roll 4d6, subtract the result of rolling 2d6. The 2d6 stay in the results as subtracted dice (`RolledDie.subtracted`, with a negative `result`), so a push can re-roll them
* cap/clamp:
  * `4d20 C<5` -- roll 4d20, change any value < 5 to 5
  * `4d20 C>15` -- roll 4d20, change any value > 15 to 15
* sorting dice:
  * `4d6 s` -- roll 4d6, lowest first
  * `4d6 sd` -- roll 4d6, highest first
* totals:
  * `{2d6+1}` -- turn the roll into one number. The dice move to `discarded`

* scoring dice rolls:
  * counting:
    * `4d6 #` -- how many results? 
      * For example, you might use this to count # of dice above a target. `(5d10 -<6)#` -- roll 5 d10, drop any less than 6, count results
    * `4d6 #>3` -- roll 4d6, count any > 3
    * `4d6 #<3` -- roll 4d6, count any < 3
    * `4d6 #>=5` -- roll 4d6, count any >= 5
    * `4d6 #<=2` -- roll 4d6, count any <= 2
    * `4d6 #=5` -- roll 4d6, count any equal to 5
    * the target is only the number right after the operator: `4d10#>=6+2` counts dice of 6 or more, then adds 2 to the count
    * without a comparison, `+` adds to the total and `-` belongs to the target: `4d6#+3` adds 3 to the count, `4d6#-1` counts the dice that show -1. Write `4d6# - 1`, with a space after the minus, to subtract from the count
    * a count applies to the dice just before it: `2d6 + 1d6#` counts the 1d6 only. Write `(2d6 + 1d6)#` to count all three
  * successes and failures 
    * A normal count operation `#` discards the rolled dice and changes the result to be the count 
      * For example, `2d6#<=3` rolls `[3,4]` then counts which results are `<=3` , returning `[1]`
    * But, sometimes you want to be able to count successes/failures without discarding the dice rolls. 
      In this case, use modifiers `#s`, `#f`, `#cs`, `#cf` to mark the dice. The result counts the marks.
      * `6d6 #f<=2 #s>=5 #cs6 #cf1` -- roll 6d6, count results <= 2 as failures, >= 5 as successes, =6 as critical successes, =1 as critical failures
        * If this rolled `[6,2,1,5,3,5]`, the result has `successCount: 3`, `failureCount: 2`, `critSuccessCount: 1` and `critFailureCount: 1`, and all six dice stay in `results`
    * NOTE: order matters
      * `2d20 kh #cf #cs` -- roll 2d20, keep the highest, count critical successes & failures. If this 
         rolled `[1,18]`, the `1` is dropped and the result won't count a critical failure.
         If that's not the behavior you want, move the counts prior to the drop (`(2d20 #cf #cs)kh`).
         A keep or drop right after a count needs the parentheses.
      
* labeled groups (for multi-pool rolls like Year Zero Engine, Cortex Prime, etc.)
  * `"Attack": 2d6, "Damage": 1d8` -- roll two labeled groups; results are separated into `GroupResult` objects accessible via `RollSummary.groups`
  * `"Strength": 4d6kh3, "Dexterity": 4d6kh3` -- labels work with any sub-expression including keep/drop
  * Labels preserve individual dice identity (no totalization). Unlabeled comma expressions (`2d6, 1d8`) totalize each side for backward compatibility.
  * To show separate results, such as an attack and its damage, label each pool and read the total of each group. `"Attack": 1d20+5, "Damage": 2d6` has one total for `Attack` and one for `Damage`. `RollSummary.total` adds all groups together, so ignore it here.
  * Discarded dice retain their group label, so `GroupResult.discarded` correctly reflects which group they came from.

* tags (client-defined metadata on expressions)
  * `2d6 @type=fire` -- attach a key-value tag to a roll
  * `2d6 @type=fire @source=spell` -- multiple tags on the same expression
  * Tags are stored on `GroupResult.tags` (when used with labels) or on `RollResult.tags`
  * `(4d6 @type=fire) kh3` -- a tag in parentheses stays with its pool through operators on that pool, such as keep, explode and scoring
  * `(2d6 @type=fire) + 1d8` -- the sum has no tag, because the tag is for the `2d6` only. To tag the whole sum, write it at the end: `2d6 + 1d8 @type=fire`
  * `("A": 2d6, "B": 1d8) @type=fire` -- with a comma, a tag for every group needs parentheses. Without them it is for the last group only
  * Tag names are letters only. Tag values cannot contain spaces, commas, closing parentheses, or closing braces

* push tags (rules for `reroll()`, see [Push rules in the formula](#push-rules-in-the-formula))
  * `5d6#s6 @push=1` -- the roll can be pushed once. `N` must be 1 or more. Without `@push`, pushes are unlimited
  * `3d6#s6#f1 @lock=sf` -- a push keeps the dice counted as successes or failures
  * `@lock=s` keeps successes and critical successes (the default), `@lock=sf` also keeps failures and critical failures, `@lock=f` keeps only failures and critical failures, `@lock=none` re-rolls every die
  * Any other value of `@push` or `@lock` is a `FormatException`

* named dice (custom faces with numbers, symbols or both, see [Custom dice](#custom-dice))
  * `4dfate` -- roll 4 of the die named "fate", which the app passes in: `DiceExpression.create('4dfate', dice: [fate])`
  * The whole word after `d` is the name. Put a space before an operator that starts with a letter: `4dfate kh`
  * **Names are lowercase letters** -- `4dfate`, not `4dFate`. This avoids conflicts with the built-in `dF` (fudge) and `D66` notation. `f` is reserved for fudge dice.

* arithmetic operations
  * parenthesis to force a certain order of operations
  * addition is a little special -- could be a sum of ints, or it can be used to aggregate results of multiple dice rolls
    * Addition of integers is the usual sum
      * `4+5`
      * `2d6 + 1`
    * Addition of roll results combines the results (use parens to ensure the order of operations is what you desire)
      * `(5d6+5d10)-L2` -- roll 5d6 and 5d10, and from aggregate results drop the lowest 2.
      * `5d6+5d10-L2` -- roll 5d6 and 5d10, and from only the 5d10 results drop the lowest 2. equivalent to `5d6+(5d10-L2)`
  * `*` for multiplication
  * `-` for subtraction
  * numbers must be integers
  * division is not supported.


# Dice Roller

The library uses a pluggable `DiceRoller` abstraction. You can use the built-in RNG roller,
feed in physical dice results, or implement your own roller for 3D dice engines, Bluetooth dice,
camera-read dice, or any other source.

## RNG Roller (default)

By default, `RNGRoller(Random.secure())` is used. You can select other RNGs when creating the
dice expression. `Random()` will be faster than `Random.secure()`; if you're doing lots of rolls
for use cases where security doesn't matter, you will want to use `Random()`.

```dart
  // Secure RNG (default)
  final diceExpr = DiceExpression.create('2d6');

  // Fast pseudo-random
  final fastExpr = DiceExpression.create('2d6', roller: RNGRoller(Random()));

  // Seeded for deterministic/reproducible results (great for testing)
  final seededExpr = DiceExpression.create('2d6', roller: RNGRoller(Random(42)));

  final roll = await diceExpr.roll();
  final stats = await fastExpr.stats();
```

## PreRolledDiceRoller (physical dice, manual entry)

When dice are rolled externally (physical dice, camera-read, manual entry), pass the results
in and get a full `RollSummary` with all the engine's features (keep/drop, exploding, labels,
groups, scoring, etc.).

```dart
  // User rolled physical dice and got: 3, 5, 2, 6 for Attack, 4 for Damage
  final dice = DiceExpression.create(
    '"Attack": 4d6kh3, "Damage": 1d8',
    roller: PreRolledDiceRoller([3, 5, 2, 6, 4]),
  );
  final summary = await dice.roll();
  // summary.groups?['Attack']?.total == 14 (kept 5+3+6, dropped 2)
  // summary.groups?['Damage']?.total == 4
```

Values are consumed in the order the parser requests rolls. If the expression needs more
values than provided (e.g., exploding dice trigger extra rolls), a
`PreRolledDiceRollerExhaustedException` is thrown. Values left over after the roll are ignored.

## CallbackDiceRoller (interactive / async dice input)

For interactive scenarios where you prompt the user for each roll as needed (3D dice
engines that settle asynchronously, Bluetooth dice, or a "what did you roll?" UI prompt):

```dart
  final dice = DiceExpression.create(
    '4d6kh3',
    roller: CallbackDiceRoller(
      rollCallback: ({
        required int ndice,
        required int nsides,
        required int min,
        required DieType dieType,
      }) async {
        // Prompt user: "Roll 4d6, what did you get?"
        // Or: wait for 3D dice physics to settle
        // Or: read from Bluetooth dice hardware
        return [3, 5, 2, 6];
      },
      rollValsCallback: <T>(int ndice, List<T> vals, {required DieType dieType}) async {
        // For fudge dice and inline faces such as 1d[2,3,5,7]: one of vals for each die
        return List.filled(ndice, vals.first);
      },
    ),
  );
  final summary = await dice.roll();
```

`CallbackDiceRoller` is more powerful than `PreRolledDiceRoller` for real dice input because
it handles **on-demand requests**. With exploding dice (`4d6!`), you can't know upfront how
many rolls you'll need -- a max roll triggers an extra roll. `CallbackDiceRoller` will call
your callback again: "Roll 1 more d6" (the explosion). `PreRolledDiceRoller` would throw
if it runs out of pre-supplied values.

## Custom DiceRoller implementations

Implement the `DiceRoller` abstract class for full control:

```dart
class My3DDiceRoller extends DiceRoller {
  @override
  Stream<int> roll({
    required int ndice,
    required int nsides,
    int min = 1,
    DieType dieType = DieType.polyhedral,
  }) async* {
    // Launch 3D dice animation, wait for physics to settle
    for (var i = 0; i < ndice; i++) {
      final result = await launchAndWaitForDie(nsides);
      yield result;
    }
  }

  @override
  Stream<T> rollVals<T>(int ndice, List<T> vals,
      {DieType dieType = DieType.polyhedral}) async* {
    for (var i = 0; i < ndice; i++) {
      final result = await launchAndWaitForCustomDie(vals);
      yield result;
    }
  }
}
```

## Values from outside are checked

The parser checks what every roller returns, including `CallbackDiceRoller` and your own rollers. A roll,
step or push throws a `RangeError` when:

* there is not one value for each die, such as two values for `3d6`;
* a value is not a face of the die, such as 7 for a d6 or 4 for `d[2,3,5,7]`. For a [custom die](#physical-custom-dice)
  the value is the position of a face.

# CLI Usage

There's no executable in bin, but there's an example CLI at `example/main.dart`. 

Usage:
```
❯ dart run example/main.dart -h
Usage:
-n, --num                       Number of times to roll the expression
                                (defaults to "1")
-o, --output                    output type

          [plain] (default)     output using toString
          [json]                output JSON
          [pretty]              output result summary and detailed results of evaluating the expression tree

-r, --random                    Random number generator to use.

          [secure]              secure random
          [pseudo] (default)    pseudorandom generator
          [<integer>]           pseudorandom generator initialized with given seed

-v, --[no-]verbose              Enable verbose logging
-s, --[no-]stats                Output statistics for the given dice expression. Uses n=10000 unless overridden
-h, --[no-]help
```

Examples:

The `-r 42` option seeds the random number generator, so these rolls repeat. Statistics (`-s`) ignore the seed, so
your numbers will differ a little.

```console
❯ dart run example/main.dart -r 42 '3d6'
(3d6) ===> RollSummary(total: 4, results: [2(d6), 1(d6), 1(d6)])

# run N number of rolls
❯ dart run example/main.dart -r 42 -n5 '3d6'
(3d6) ===> RollSummary(total: 4, results: [2(d6), 1(d6), 1(d6)])
(3d6) ===> RollSummary(total: 9, results: [2(d6), 4(d6), 3(d6)])
(3d6) ===> RollSummary(total: 9, results: [2(d6), 2(d6), 5(d6)])
(3d6) ===> RollSummary(total: 10, results: [5(d6), 4(d6), 1(d6)])
(3d6) ===> RollSummary(total: 16, results: [4(d6), 6(d6), 6(d6)])

# show statistics for a dice expression
❯ dart run example/main.dart -s '3d6'
{mean: 10.5, stddev: 2.96, min: 3, max: 18, count: 10000, histogram: {3: 53, 4: 139, 5: 256, 6: 446, 7: 717, 8: 955, 9: 1127, 10: 1265, 11: 1297, 12: 1137, 13: 955, 14: 713, 15: 463, 16: 284, 17: 143, 18: 50}}
```

Labels, tags, and groups:
```console
# labeled groups -- produces GroupResult objects in JSON output
❯ dart run example/main.dart -o json -r 42 '"Attack": 2d6, "Damage": 1d8'
{"expression":"...","total":8,"results":[{"result":2,...,"groupLabel":"Attack"},{"result":1,...,"groupLabel":"Attack"},{"result":5,...,"groupLabel":"Damage"}],"detailedResults":{...},"groups":{"Attack":{"label":"Attack","total":3,"results":[...]},"Damage":{"label":"Damage","total":5,"results":[...]}}}

# labeled groups with keep/drop -- discarded dice retain their group label
❯ dart run example/main.dart -o json -r 42 '"Attack": 4d6kh3, "Damage": 1d8'
# Attack group has 3 kept results + 1 discarded die, all with groupLabel:"Attack"

# tags -- attach key-value metadata to groups
❯ dart run example/main.dart -o json -r 42 '"Fire": 2d6 @type=fire @source=spell'
# output includes: "tags":{"type":"fire","source":"spell"} on the Fire group

# all-discarded labeled group (e.g., drop all from one pool)
❯ dart run example/main.dart -o json -r 42 '"Attack": 2d6-H2, "Damage": 1d8'
# Attack group has 0 results, 2 discarded -- group is still present (not lost)
```

Sometimes it's nice to change the output type so you can see the graph of results:
```console
# show the result graph:
❯ dart run example/main.dart -r 42 -o pretty '3d6 #cs #cf'
(((3d6) #cs ) #cf ) ===> RollSummary(total: 4, results: [1(d6❌), 1(d6❌), 2(d6)], critFailureCount: 2)
  (((3d6) #cs ) #cf ) =count=> RollResult(total: 4, results: [1(d6❌), 1(d6❌), 2(d6)])
      ((3d6) #cs ) =count=> RollResult(total: 4, results: [2(d6), 1(d6), 1(d6)])
          (3d6) =rollDice=> RollResult(total: 4, results: [2(d6), 1(d6), 1(d6)])

❯ dart run example/main.dart -r 42 -o json '3d6 #cs #cf'
{"expression":"(((3d6) #cs ) #cf )","total":4,"critFailureCount":2,"results":[{"result":1,"nsides":6,"dieType":"polyhedral","critFailure":true},{"result":1,"nsides":6,"dieType":"polyhedral","critFailure":true},{"result":2,"nsides":6,"dieType":"polyhedral"}],"detailedResults":{"expression":"(((3d6) #cs ) #cf )","opType":"count","results":[{"result":1,"nsides":6,"dieType":"polyhedral","critFailure":true},{"result":1,"nsides":6,"dieType":"polyhedral","critFailure":true},{"result":2,"nsides":6,"dieType":"polyhedral"}],"left":{"expression":"((3d6) #cs )","opType":"count","results":[{"result":2,"nsides":6,"dieType":"polyhedral"},{"result":1,"nsides":6,"dieType":"polyhedral"},{"result":1,"nsides":6,"dieType":"polyhedral"}],"left":{"expression":"(3d6)","opType":"rollDice","results":[{"result":2,"nsides":6,"dieType":"polyhedral"},{"result":1,"nsides":6,"dieType":"polyhedral"},{"result":1,"nsides":6,"dieType":"polyhedral"}],"total":4},"total":4},"total":4,"critFailureCount":2}}
```

## Statistics output


I often wonder, "what range of values should I expect?" or "how likely will this roll explode or compound?" 

To explore that, you can use stats output: 

```console
# roll 4d6
❯ dart run example/main.dart -s '4d6'
{mean: 14.0, stddev: 3.38, min: 4, max: 24, count: 10000, histogram: {4: 11, 5: 28, 6: 67, 7: 153, 8: 235, 9: 416, 10: 628, 11: 845, 12: 929, 13: 1076, 14: 1177, 15: 1070, 16: 973, 17: 811, 18: 661, 19: 396, 20: 249, 21: 154, 22: 84, 23: 29, 24: 8}}

# roll 4d6 explode
❯ dart run example/main.dart -s '4d6!'
{mean: 16.8, stddev: 6.6, min: 4, max: 66, count: 10000, histogram: {4: 7, 5: 33, 6: 80, 7: 167, 8: 273, 9: 430, 10: 521, 11: 626, 12: 715, 13: 672, 14: 739, 15: 662, 16: 606, 17: 570, 18: 564, 19: 504, 20: 417, 21: 374, 22: 315, 23: 293, 24: 227, 25: 203, 26: 165, 27: 142, 28: 122, 29: 100, 30: 68, 31: 63, 32: 64, 33: 61, 34: 37, 35: 36, 36: 30, 37: 20, 38: 20, 39: 25, 40: 7, 41: 6, 42: 8, 43: 5, 44: 3, 45: 4, 46: 4, 47: 1, 48: 1, 49: 1, 50: 1, 51: 2, 52: 1, 53: 1, 54: 1, 56: 1, 62: 1, 66: 1}}

# roll 4d6 compounding
❯ dart run example/main.dart -s '4d6!!'
{mean: 16.7, stddev: 6.37, min: 4, max: 53, count: 10000, histogram: {4: 7, 5: 34, 6: 87, 7: 153, 8: 295, 9: 395, 10: 501, 11: 579, 12: 729, 13: 747, 14: 737, 15: 709, 16: 665, 17: 580, 18: 555, 19: 471, 20: 420, 21: 366, 22: 306, 23: 297, 24: 245, 25: 185, 26: 161, 27: 149, 28: 103, 29: 99, 30: 67, 31: 81, 32: 57, 33: 45, 34: 39, 35: 20, 36: 22, 37: 18, 38: 15, 39: 9, 40: 12, 41: 9, 42: 8, 43: 5, 44: 3, 45: 5, 46: 3, 47: 2, 48: 1, 49: 2, 52: 1, 53: 1}}
```

Or, if I wonder, "in those rolls, how many times might I see a roll >=6?". For that case, I can include a count operation


```console
❯ dart run example/main.dart -s '4d6 #>=6'
{mean: 0.665, stddev: 0.742, min: 0, max: 4, count: 10000, histogram: {0: 4818, 1: 3866, 2: 1168, 3: 139, 4: 9}}

❯ dart run example/main.dart -s '4d6! #>=6'
{mean: 0.82, stddev: 1.01, min: 0, max: 9, count: 10000, histogram: {0: 4805, 1: 3147, 2: 1360, 3: 487, 4: 148, 5: 38, 6: 14, 9: 1}}

❯ dart run example/main.dart -s '4d6!! #>=6'
{mean: 0.666, stddev: 0.754, min: 0, max: 4, count: 10000, histogram: {0: 4861, 1: 3811, 2: 1142, 3: 176, 4: 10}}
```


# Reacting to dice rolls in your application

If you're using this package within an app, you probably want to display dice-rolling events to the user.

There's a couple ways for you to act on roll results. Depending on your use-case, one or more will hopefully fit your needs.

## Traversing the result graph
Use the 'left' and 'right' fields of each RollResult node to walk the graph. For an example, see [simple.dart](example/simple.dart)

When a dice expression is parsed, it creates a binary tree to evaluate the roll. 

For example, the expression `(3d6 + 3d6!) kh3` means "roll 3d6 and 3d6!, combine results. Keep the 3 highest"
and it creates a graph like:

```mermaid
flowchart TD;
    DROP --> ADD;
    ADD --> ROLLB;
    ADD --> EXPLODE;
    EXPLODE --> ROLLA;
    
    DROP(["(3d6 + 3d6!) kh 3"]);
    ADD(["(3d6 + 3d6!)"]);
    ROLLB(["3d6"]);
    EXPLODE(["(3d6)!"]);
    ROLLA(["3d6"]);
```

When you roll the dice expression, it traverses the tree from the bottom up and rolls dice or performs the 
requested operations.

```mermaid
flowchart TD
    subgraph dice expr
        DROP --> ADD;
        ADD --> ROLLB;
        ADD --> EXPLODE;
        EXPLODE --> ROLLA;
    end

    subgraph results
        SUMMARY ---|details| DROP_RESULT;
        DROP_RESULT -->|left| ADD_RESULT;
        ADD_RESULT -->|left| ROLLB_RESULT;
        ADD_RESULT -->|right| EXPLODE_RESULT;
        EXPLODE_RESULT -->|left| ROLLA_RESULT;
    end 
    
    ROLLB -.->|#1| ROLLB_RESULT@{ shape: doc, label: "RollResult <br/><br/>results: 1,5,2"};
    ROLLA -.->|#2| ROLLA_RESULT@{ shape: doc, label: "RollResult <br/><br/>results: 2,3,6" };
    EXPLODE -.->|#3| EXPLODE_RESULT@{ shape: doc, label: "RollResult <br/><br/>results: 6,4,2,3"};
    ADD -.->|#4| ADD_RESULT@{ shape: doc, label: "RollResult <br/><br/>results: 1,5,2,6,4,2,3"};
    DROP -.->|#5| DROP_RESULT@{ shape: doc, label: "RollResult<br/><br/>results: 6,5,4<br/>discarded: 3,2,2,1"};
    
    DROP(["(3d6 + 3d6!) kh 3"]);
    ADD(["(3d6 + 3d6!)"]);
    ROLLB(["3d6"]);
    EXPLODE(["(3d6)!"]);
    ROLLA(["3d6"]);
    SUMMARY@{ shape: doc, label: "RollSummary<br/><br/>total: 15 <br/>results: 6,5,4<br/>discarded: 3,2,2,1" };
```

## Convert a roll to JSON

```dart
  final summary = await DiceExpression.create('2d20kh').roll();
  final Map<String, dynamic> json = summary.toJson();
```

For a roll of 4 and 16, the map looks like this. Fields that are 0, false or empty are left out.

```json
{
  "expression": "((2d20) kh )",
  "total": 16,
  "results": [
    {
      "result": 16,
      "nsides": 20,
      "dieType": "polyhedral"
    }
  ],
  "discarded": [
    {
      "result": 4,
      "nsides": 20,
      "dieType": "polyhedral",
      "discarded": true
    }
  ],
  "detailedResults": {
    "expression": "((2d20) kh )",
    "opType": "drop",
    "results": [
      {
        "result": 16,
        "nsides": 20,
        "dieType": "polyhedral"
      }
    ],
    "discarded": [
      {
        "result": 4,
        "nsides": 20,
        "dieType": "polyhedral",
        "discarded": true
      }
    ],
    "left": {
      "expression": "(2d20)",
      "opType": "rollDice",
      "results": [
        {
          "result": 4,
          "nsides": 20,
          "dieType": "polyhedral"
        },
        {
          "result": 16,
          "nsides": 20,
          "dieType": "polyhedral"
        }
      ],
      "total": 20
    },
    "total": 16
  }
}
```

## Listen to RollResult events

You can register one or more listeners that will be informed of roll events.
There is a default logging listener that logs at FINE level.
```dart 

    // if you want to listen to every individual operation within the expression
    DiceExpression.registerListener((rollResult) {
      stdout.writeln('${rollResult.opType.name} -> $rollResult');
    });

    // if you want to listen for the RollSummary
    DiceExpression.registerSummaryListener((rollSummary) {
      stdout.writeln('$rollSummary');
    });

```

Alternatively, you may not want to know _all_ roll events, and are only interested in
the events for your specific roll. In that case, pass an 'onRoll' method to the `roll()` method
```dart 
  DiceExpression.create('2d20kh').roll(
    onRoll: (rr) => stdout.writeln('roll - $rr'),
    onSummary: (summary) => stdout.writeln('summary - $summary')
  );
```


# Choosing dice after a roll

Many games let the player decide what happens to each die once it has landed. `applyActions()` takes a
`RollSummary` and one `DieAction` per die, and returns a new `RollSummary`:

| Action | What happens to the die |
| --- | --- |
| `keep` | stays as it is |
| `drop` | moves to `discarded` |
| `reroll` | moves to `discarded`, and a new die takes its place |
| `rollAnother` | stays, marked `exploded`; a new die marked `explosion` follows it |

```dart
  final rolled = await DiceExpression.create('5d10+4 @keep=3').roll();

  // The player tapped the first, third and fifth die
  final picked = {0, 2, 4};
  final kept = await applyActions(
    rolled,
    (index, die) => picked.contains(index) ? DieAction.keep : DieAction.drop,
  );

  // Each kept 10 that has not given its extra die yet gives one
  final exploded = await applyActions(
    kept,
    (index, die) => die.result == 10 && !die.exploded
        ? DieAction.rollAnother
        : DieAction.keep,
    roller: RNGRoller(),
  );
```

* **Pick dice by index.** `index` is the die's place in `summary.results`. Two dice of the same kind that
  show 1 are equal under `==`, so picking by value picks both.
* **The index is not the order rolled.** A count operator moves the dice it matches to the front:
  `4d10#s>=6` that rolls 2, 7, 3, 4 has the results 7, 2, 3, 4.
* Constants, such as the `+4` above, always stay.
* A new die is of the same kind as the die it comes from, in the same group, scored by the same `#s`, `#f`,
  `#cs` and `#cf` and under the same `@lock` rule. It is subtracted when that die is.
* The earlier summary does not change. To undo a step, go back to it.
* The library does not enforce the rules of a game. A tag such as `@keep=3` reaches the app in
  `detailedResults.tags`, also after a step or a push, and the app decides whether the player may confirm.

[Push](#push--re-roll) is a preset of this step for games that lock some dice and re-roll the rest.

## Steps with dice from outside

A step takes any `DiceRoller`, so physical dice, 3D dice and Bluetooth dice work for every action.
`diceToRoll()` takes the same arguments and lists the dice that will get a new die, in the order the
roller is asked for them. `rerollableDice()` does the same for a push. There are two ways to use it:

```dart
  DieAction actionFor(int index, RolledDie die) =>
      picked.contains(index) ? DieAction.reroll : DieAction.keep;

  // 1. Tell the player which dice to pick up, then feed in what they show
  final toRoll = diceToRoll(rolled, actionFor); // for example three d10
  final typedIn = await applyActions(
    rolled,
    actionFor,
    roller: PreRolledDiceRoller([4, 9, 2]),
  );

  // 2. Ask for each die when the step needs it
  final onDemand = await applyActions(
    rolled,
    actionFor,
    roller: myCallbackDiceRoller,
  );
```

* Pass a `roller` whenever the step rolls a die. Without one, the new dice are random.
* The roller is asked for one die at a time.
* Each die takes one value: the face it shows, also when the die is subtracted. A D66 takes two d6 values,
  the tens and then the ones.
* `PreRolledDiceRoller` ignores values left over after the step. Compare the number of values with
  `diceToRoll()` first when a player types them in.
* Use the same summary and the same choice for `diceToRoll()` and `applyActions()`. If the player changes the choice
  while typing, call `diceToRoll()` again and ask for new values, or a value can go to the wrong die.

# Push / Re-roll

The push mechanic (Year Zero Engine, etc.) allows locking certain dice and re-rolling the rest.
`reroll()` is a preset of the [step above](#choosing-dice-after-a-roll): it re-rolls every die that is not
locked, marks the dice it keeps `locked`, and adds 1 to `pushCount`. Other steps do neither.
It operates on a `RollSummary` result. The formula can set the push rules with tags
(see [Push rules in the formula](#push-rules-in-the-formula)), or the caller passes a `lockWhere` predicate.

```dart
import 'package:mythic_dice_parser/mythic_dice_parser.dart';

void main() async {
  final dice = DiceExpression.create('"Attack": 4d6');
  final summary = await dice.roll();

  // Lock dice >= 5, re-roll the rest
  final pushed = await reroll(
    summary,
    lockWhere: (die) => die.result >= 5,
    roller: RNGRoller(),
  );

  // pushed.results contains locked dice (unchanged) + newly rolled dice
  // All dice retain their groupLabel through the push
  print(pushed);

  // Which dice a push would re-roll (empty: nothing to push)
  final toRoll = rerollableDice(pushed, lockWhere: (die) => die.result >= 4);
  print(toRoll);

  // Multi-push: push again, locking more dice
  final pushed2 = await reroll(
    pushed,
    lockWhere: (die) => die.result >= 4,
    roller: RNGRoller(),
  );
  print(pushed2);
}
```

## Scoring pushed dice

A push scores each new die with the count operators (`#s`, `#f`, `#cs`, `#cf`) that
looked at the die it replaces. Those rules are recorded on every die as
`RolledDie.scoreRules` and carried over to the new die, so a second push scores the same way.

```dart
  final summary = await DiceExpression.create('"Base": 3d6#s6, "Skill": 2d6#s>=5').roll();

  // Year Zero style: keep the successes, re-roll the rest
  final pushed = await reroll(
    summary,
    lockWhere: (die) => die.success,
    roller: RNGRoller(),
  );
  // A new 5 is a success in "Skill" but not in "Base"
  print(pushed.groups?['Skill']?.successCount);
```

Only scoring is applied again. Operators that change the dice are not run a second time:

| Operator in the formula | What a pushed (new) die does |
| --- | --- |
| count `#s` `#f` `#cs` `#cf` | scored by the rules of the die it replaces |
| clamp `c<` `c>` | keeps the face it rolled; not clamped |
| drop / keep `kh` `-l` `-<` ... | takes the place of a kept die; dropped dice stay dropped and nothing is dropped again |
| explode `!`, compound `!!`, penetrate `p` | does not explode. A die an explosion added is re-rolled like any other die. After `!` it has the rules of counts written after the explosion only, and after `!"symbol"` also those of the die it came from |
| reroll `r` `ro` | keeps the face it rolled; not re-rolled again |
| sort `s` `sd` | stays in the position of the die it replaces |
| subtraction `-` | both sides re-roll. A new die in the place of a subtracted die is scored by the face it rolled, then subtracted |
| plain count `#`, `*`, unlabeled `,`, totals | the result is a constant and is never re-rolled |

`scoreRules` is not part of die equality or `toJson()`.

## Push re-rolls both sides of a subtraction

In `2d6#s6 - 2d6#s6` each pool is scored by its own `#s6`, and a push re-rolls the dice of
both pools that are not successes. Each side follows its own `@lock` rule:
`2d6#s6#f1 - (2d6#s6#f1 @lock=sf)` re-rolls the 1s of the first pool only.

* The subtracted dice have `subtracted: true` and a negative `result` (a 3 is `-3`), so
  `total` adds them up as before. A `lockWhere` passed to `reroll()` sees that negative
  `result`.
* `successCount` and the other counts do not count subtracted dice.
* Multiplication is not pushable: `2d6*2` is one constant.
* A subtraction inside the right side of another one is one constant, so a die is subtracted at
  most once: in `10 - (2d6 - 1d6)` the 1d6 is not pushable.
* An operator that reads the difference die by die (count, score, keep, drop, clamp, reroll,
  explode, compound), as in `(2d6 - 1d6)kh1`, sees the subtracted dice as one negative
  constant. Those dice are not pushable.

## Push rules in the formula

Two tags set the push rules, so they travel with the formula text:

| Tag | Applies to | Effect |
| --- | --- | --- |
| `@push=N` | the whole roll, wherever it is written | the roll may be pushed `N` times (`N` ≥ 1). Without it, pushes are unlimited |
| `@lock=s` | the dice under the tag | keep successes and critical successes. This is the default |
| `@lock=sf` | the dice under the tag | also keep failures and critical failures |
| `@lock=f` | the dice under the tag | keep only failures and critical failures; successes re-roll |
| `@lock=none` | the dice under the tag | keep nothing; every die re-rolls |

A tag written after a pool applies to that pool. A tag written after a parenthesised roll
applies to every pool in it. When tags overlap:

* a pool's own tag wins: in `("A": 2d6#s6 @lock=s, "B": 2d6#s6) @lock=none`, pool `A` keeps its successes;
* the smallest `@push` across the formula is the limit: `("A": 2d6 @push=2, "B": 2d6 @push=1)` and `(3d6 @push=1) @push=3` can both be pushed once;
* a tag repeated side by side keeps its last value: `3d6 @push=1 @push=3` can be pushed three times.

The dice a push rolls take the place, scoring rules and `@lock` rule of the dice they replace.

```dart
  // Forbidden Lands: 6s lock, and 1s on base and gear dice lock too. One push.
  final summary = await DiceExpression.create(
    '("Base": 3d6#s6#f1 @lock=sf, "Skill": 2d6#s6, "Gear": 1d6#s6#f1 @lock=sf) @push=1',
  ).roll();

  final toRoll = rerollableDice(summary); // no lockWhere: the formula decides
  final pushed = await reroll(summary, roller: RNGRoller());

  print(pushed.pushCount); // 1
  print(pushed.pushLimit); // 1: hide Push once pushCount reaches pushLimit
```

`reroll()` and `rerollableDice()` follow the `@lock` rules when no `lockWhere` is passed.
A `lockWhere` replaces them. `RollSummary.pushLimit` is `null` without a `@push` tag.
`reroll()` does not enforce the limit; the caller compares `pushCount` with `pushLimit`.
`RolledDie.pushLock` holds each die's `@lock` rule and, like `scoreRules`, is not part of
die equality or `toJson()`.

# Custom dice

A `NamedDie` has the faces you give it. A face can show a number, symbols, both, or nothing. Pass the dice
in with each roll:

```dart
final ring = NamedDie('ring', [
  DieFace(), // blank
  DieFace(symbols: ['opportunity', 'strife']),
  DieFace(symbols: ['opportunity']),
  DieFace(symbols: ['success', 'strife']),
  DieFace(symbols: ['success']),
  DieFace(symbols: ['explosive', 'strife']),
]);
final fate = NamedDie.numbers('fate', [-1, -1, 0, 0, 1, 1]); // numbers only

final roll = await DiceExpression.create(
  '"Ring": 3dring, "Luck": 1dfate + 2',
  dice: [ring, fate],
).roll();

roll.symbolCounts; // such as {success: 2, strife: 1}
roll.groups?['Ring']?.symbolCounts['success'] ?? 0;
roll.results.first.face?.symbols; // the pictures to draw for this die
```

* A symbol is a string of your choice, which your app maps to a picture. A face can list the same symbol twice.
* `symbolCounts` counts the kept dice. Discarded dice do not count.
* The library does not cancel symbols or decide what a success is. `#s` and `successCount` score numbers and
  have nothing to do with a symbol called `success`.
* `result` is 0 for a face without a number. `die.face?.number` is `null` then, and 0 for a face that shows 0.
* `die.namedDie` is the definition, and `die.position` the face it landed on, counted from 1.
* A die needs at least two faces. Two dice with the same name in one call are an `ArgumentError`.

[Steps](#choosing-dice-after-a-roll) and [pushes](#push--re-roll) work on custom dice. A symbol is not a success
to the `@lock` tags, so pass `lockWhere` to `reroll()` to keep the dice that show one.

## Operators and custom dice

`DiceExpression.create` throws a `FormatException` that names the operator and the die when they do not fit:

* Keep, drop, sort, clamp, re-roll, explode on a number, scoring, `#` with a target and `-` need a number on every face.
* `*`, the right side of `-`, `!!`, `{}` and a comma without labels subtract dice or add them up to one number. They
  refuse a die with symbols, because the symbols would be lost. To roll pools together, join them with `+`, or
  label them and separate them with commas.
* `3dring#` works on any die and gives the number of dice.
* An operator that needs a number after it, such as `#>`, `r` or `c>`, is refused without one.

## Exploding on a symbol

Put the symbol in double quotes after `!`. Every die that shows it gives one extra die of the same type, and the
extra die can do it again. In Warhammer Fantasy Roleplay 3rd edition, a Righteous Success does this:

```dart
final expertise = NamedDie('expertise', [
  DieFace(),
  DieFace(symbols: ['success']),
  DieFace(symbols: ['success', 'righteous']),
  DieFace(symbols: ['boon']),
  DieFace(symbols: ['boon']),
  DieFace(symbols: ['comet']),
]);

DiceExpression.create('2dexpertise !"righteous"', dice: [expertise]);
```

* `!o"righteous"` explodes once: the extra dice do not explode.
* A die gives one extra die, also when it shows the symbol twice. A second explode on a symbol, as in
  `!"explosive" !"flame"`, skips the dice that have already given one.
* Dice without the symbol stay as they are, so `(3dring + 2dskill + 1d6) !"explosive"` works.
* The symbol must be spelled as it is on the face, with the same capitals. It can have spaces, but no double quote.
* The result is the same as `DieAction.rollAnother` on each unexploded die with the symbol until none is left. The
  extra dice are in the group of the die they come from, with its scoring and its `@lock` rule. Every die that gave
  an extra die is marked `exploded`. The order of the dice can differ: the formula finishes one die and its extra
  dice before it goes on to the next. A chain stops after 1,000 extra dice, as with `!`.
* `DiceExpression.create` throws a `FormatException` when no die before the operator can show the symbol, and when a
  die shows it on every face, because that would never end. `!o` works on such a die, and so does a count of 0.

When the player decides which dice explode, as in Legend of the Five Rings, use a
[step](#choosing-dice-after-a-roll) instead.

## Physical custom dice

A roller gives the **position** of the face that landed, from 1 to the number of faces, and not the number on
the face. That is also true for a die with only numbers.

```dart
  // Typed in up front: the player's three ring dice show faces 6, 2 and 5
  PreRolledDiceRoller([6, 2, 5]);

  // Asked for on demand: show the player the die and its faces
  CallbackDiceRoller(
    rollCallback: askForNumbers,
    rollValsCallback: askForValues,
    rollFacesCallback: (ndice, die) => askForFaces(ndice, die.name, die.faces),
  );
```

Without `rollFacesCallback`, `rollCallback` is asked for a plain die with as many sides, `3d6` for three ring dice.
The same goes for a roller you wrote yourself: override `rollFaces()` to show the die. Before a step,
`diceToRoll()` lists the dice to pick up, and each one has its `namedDie`.

## Saving custom dice

`toJson()` writes the full definition and the position of every custom die, so a saved roll still works after you
change or delete the die. An app that saves its own fields must save `namedDie.toJson()` and `position` as well.
To rebuild a die, start from its face and add the flags:

```dart
  final die = RolledDie.copyWith(
    RolledDie.named(
      die: NamedDie.fromJson(json['namedDie'] as Map<String, dynamic>),
      position: json['position'] as int,
    ),
    result: json['result'] as int? ?? 0, // toJson() leaves out a 0
    groupLabel: json['groupLabel'] as String?,
    success: json['success'] as bool?,
    locked: json['locked'] as bool?,
    subtracted: json['subtracted'] as bool?,
  );
```

Restore the other flags your app shows in the same way. A push keeps `locked` dice, and by default those with
`success` or `critSuccess`. It subtracts the new die when the old one was `subtracted`. The `scoreRules` and
`pushLock` of a die are not in `toJson()`.

## Moving from the registry

`DiceExpression.registerDieType`, `unregisterDieType`, `clearDieTypes` and `getDieType` are gone. Pass the dice to
each roll:

```dart
// Before
DiceExpression.registerDieType('fate', [-1, -1, 0, 0, 1, 1]);
await DiceExpression.create('4dfate').roll();

// After
final fate = NamedDie.numbers('fate', [-1, -1, 0, 0, 1, 1]);
await DiceExpression.create('4dfate', dice: [fate]).roll();
```

* A name must be lowercase. The registry changed `Fate` to `fate`.
* A roller gets `rollFaces()` instead of `rollVals()`, and answers with a position instead of a value.
* A die needs two faces. The registry took one.

# Features and bugs

Please file feature requests and bugs at the [issue tracker][tracker].

[tracker]: https://github.com/Jason-Holt-Digital/mythic-dice-parser/issues
