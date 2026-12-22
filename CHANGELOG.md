# Changelog

## [10.0.1](https://github.com/Jason-Holt-Digital/mythic-dice-parser/compare/v10.0.0...v10.0.1) (2026-12-22)


### Bug Fixes

* **parser:** add a plus after a plain count to the total, as in 8.3.0 ([#48](https://github.com/Jason-Holt-Digital/mythic-dice-parser/issues/48)) ([9666721](https://github.com/Jason-Holt-Digital/mythic-dice-parser/commit/9666721b91df70e08b8fea189ead6da095bd5534))

## [10.0.0](https://github.com/Jason-Holt-Digital/mythic-dice-parser/compare/v9.0.0...v10.0.0) (2026-12-22)


### ⚠ BREAKING CHANGES

* DiceExpression.registerDieType, unregisterDieType, clearDieTypes and getDieType are removed. Pass the dice to each roll instead: `DiceExpression.create('4dfate', dice: [fate])`. A die name must be lowercase and a die needs at least two faces. For a named die, a roller gives the position of the face from 1, and not its number.

### Features

* add Code Walkthrough automation ([#32](https://github.com/Jason-Holt-Digital/mythic-dice-parser/issues/32)) ([92b7b50](https://github.com/Jason-Holt-Digital/mythic-dice-parser/commit/92b7b50222c7278e55c069c8d5b62f1378fca75b))
* **explode:** explode custom dice on a symbol ([#46](https://github.com/Jason-Holt-Digital/mythic-dice-parser/issues/46)) ([6121bd5](https://github.com/Jason-Holt-Digital/mythic-dice-parser/commit/6121bd580b9d58651de3c333fea0ebcdb8408d55))
* **push:** add [@lock](https://github.com/lock)=f, a push that keeps only failures ([#39](https://github.com/Jason-Holt-Digital/mythic-dice-parser/issues/39)) ([2f81842](https://github.com/Jason-Holt-Digital/mythic-dice-parser/commit/2f81842bbf67343afffa22fa25a2e71383d42c89))
* roll custom dice with symbols, passed in with each roll ([#45](https://github.com/Jason-Holt-Digital/mythic-dice-parser/issues/45)) ([5fad60d](https://github.com/Jason-Holt-Digital/mythic-dice-parser/commit/5fad60d51da1464259e8defeceaab51d9dc557da))
* **roll:** let a player keep, drop, re-roll or roll another of each die ([#44](https://github.com/Jason-Holt-Digital/mythic-dice-parser/issues/44)) ([23c3a96](https://github.com/Jason-Holt-Digital/mythic-dice-parser/commit/23c3a96b9e926017b3a89d9899d0210afcd39de0))


### Bug Fixes

* **parser:** reject invalid and over-limit dice counts with FormatException ([#34](https://github.com/Jason-Holt-Digital/mythic-dice-parser/issues/34)) ([4cb36c3](https://github.com/Jason-Holt-Digital/mythic-dice-parser/commit/4cb36c37c48761fb395daf4a06f11045f530408e))
* **tags:** keep a tag with the pool it is written for ([#47](https://github.com/Jason-Holt-Digital/mythic-dice-parser/issues/47)) ([7a5945d](https://github.com/Jason-Holt-Digital/mythic-dice-parser/commit/7a5945d8f2de00ba525b0462ac012c0cd5a4699c))

## [9.0.0](https://github.com/Jason-Holt-Digital/mythic-dice-parser/compare/v8.3.0...v9.0.0) (2026-10-28)


### ⚠ BREAKING CHANGES

* Requires Dart 3.13, equatable 3 and fast_immutable_collections 12. Result types expose IList, so apps must move to fast_immutable_collections 12.

### Features

* require equatable 3, fast_immutable_collections 12 and Dart 3.13 ([#25](https://github.com/Jason-Holt-Digital/mythic-dice-parser/issues/25)) ([fc1aa9e](https://github.com/Jason-Holt-Digital/mythic-dice-parser/commit/fc1aa9eb1b55cb77d3f8abe6880230ddb5124be0))

## 8.3.0

## 📈 Enhancements
- **Push re-rolls both sides of a subtraction.** A subtraction keeps the dice of its right side in the results, with the new `RolledDie.subtracted` set and a negative `result` (a 3 is `-3`). `rerollableDice()` and `reroll()` treat them like any other die, under each die's own `@lock` rule, and a new die in the place of a subtracted die is scored by the face it rolled, then subtracted. In 8.2.0 the right side was one constant and only the left side re-rolled.
- New optional `subtracted` parameter on `RolledDie` and `RolledDie.copyWith`. `subtracted` is part of die equality and `toJson()`.

## 🛠 Breaking: a count target is only the number after it
The count operators (`#`, `#s`, `#f`, `#cs`, `#cf`, with `=`, `<`, `<=`, `>`, `>=`) now take only the number right after them as the target, and they apply to the dice just before them. In 8.2.0 the target was the whole arithmetic expression after the operator, and the count applied to the whole sum before it. These formulas roll differently:

| Formula | 8.2.0 | 8.3.0 |
| --- | --- | --- |
| `2d6#s6 - 2d6#s6` | `2d6 #s (6 - 2d6)`, then `#s6` | two scored pools subtracted |
| `2d6#s6 - 2d6` | target `6 - 2d6` | `(2d6#s6) - 2d6` |
| `2d6#s-2d6#s` | `2d6 #s (-2d6)`, then a bare `#s` | two scored pools subtracted. A number that starts dice is not a target |
| `2d6 - 2d6#s6` | scores the difference | scores the second 2d6 only |
| `2d6 + 1d6#` | counts all three dice | `2d6 + (1d6#)` |
| `4d6# - 2` | count of dice equal to -2 | the count minus 2 |
| `4d10#>=6+2` | counts dice of 8 or more | counts dice of 6 or more, then adds 2 |
| `2d6# + 5d6!>=5 + 5D66` | `2d6 # (5d6!>=5 + 5D66)` | `(2d6#) + 5d6!>=5 + 5D66` |
| `2d20 #cf #cs kh` | the `kh` was the target of `#cs` and kept nothing | `FormatException`. Write `(2d20 #cf #cs)kh` |
| `4d6#s6kh2` | target `6 kh 2` | `FormatException`. Write `(4d6#s6)kh2` or `4d6kh2#s6` |
| `6d6#s!=1` | a bare `#s` (the `!=1` was its target) | `FormatException`: there is no "not equal" count |

A count after a keep, drop, clamp, reroll or explode reads as before (`4d6kh3#s6`, `4d6-<2#`), and a parenthesized pool before a count reads as before (`(4d6+1)#s#f`). Keep, drop, clamp, reroll and explode targets do not change.

## Notes
- Every other formula of the README and the tests rolls the same total and counts as in 8.2.0 (`test/parity_8_2_0_test.dart`).
- An operator that reads a difference die by die (count, score, keep, drop, clamp, reroll, explode, compound), as in `(2d6 - 1d6)kh1`, still sees the subtracted dice as one negative constant, as in 8.2.0, so its total does not change. Those dice are not pushable.
- `successCount`, `failureCount`, `critSuccessCount` and `critFailureCount` do not count subtracted dice, so they match 8.2.0.
- A subtraction inside the right side of another subtraction folds into one constant, so a die is subtracted at most once: in `10 - (2d6 - 1d6)` the 1d6 is not pushable.
- A labeled pool on the right of a subtraction keeps its dice and its label, so its group total is negative: `2d6 - ("Penalty": 3)` has a `Penalty` group of -3. In 8.2.0 the 3 was discarded, the group total was 0, and the -3 was unlabeled.
- `isMaxResult` compares the face a subtracted die shows.
- A subtraction now keeps the discarded dice of both sides in `discarded`. 8.2.0 lost them (`2d6kh1 - 1d6` had no discarded 2d6 die).
- Multiplication stays one constant and is not pushable.

## 8.2.0

## 📈 Enhancements
- **Push rules in the formula.** Two tags set how `reroll()` pushes a roll:
  - `@push=N` (`N` ≥ 1) is how many times the roll may be pushed. It applies to the whole roll wherever it is written; the smallest `@push` across the formula is the limit. `RollSummary.pushLimit` holds it, or `null` when the formula has none (unlimited).
  - `@lock=s|sf|none` decides which dice of a pool a push keeps: successes and critical successes (`s`, the default), also failures and critical failures (`sf`), or none (`none`). A pool's own `@lock` wins over one on a parenthesised group around it. Each die, kept or discarded, records its rule as `RolledDie.pushLock` (a `PushLock`), and the dice a push rolls take the rule of the dice they replace.
- `lockWhere` is now optional on `reroll()` and `rerollableDice()`. Without it, the formula's `@lock` rules decide. A `lockWhere` that is passed replaces them, as before.
- `RollSummary.pushCount`: how many pushes led to this summary. `reroll()` returns `pushCount + 1`. `reroll()` does not enforce `pushLimit`; compare the two to decide whether a roll can be pushed again.
- New public type `PushLock`; new optional `pushLock` parameter on `RolledDie` and `RolledDie.copyWith`; new optional `pushCount` parameter on `RollSummary`.

## Notes
- `@push=0`, `@push=-1`, `@push=once`, `@lock=x` and other bad values of the two keys are now a `FormatException`. Every other `@key=value` tag parses as before.
- A formula without `@push` or `@lock` rolls and pushes exactly as in 8.1.0 with `lockWhere: (die) => die.success || die.critSuccess`.
- Tags written side by side (`2d6 @a=1 @b=2`) now parse into one `TagOp` holding all of them, so a repeated key keeps its last value, for `@lock` as it always did in `tags`. A `}` now ends a tag value, so `{2d6 @push=1}` parses.
- `RollSummary.toJson()` includes `pushCount` and `pushLimit` when they are set.
- `pushCount` and `pushLimit` are part of `RollSummary` equality.
- Pushed dice still re-apply only scoring, not `r`, `C`, `!` or keep.
- `pushLock` is not part of die equality or `toJson()`, like `scoreRules`.

## 8.1.0

## 📈 Enhancements
- **Push scores the dice it re-rolls.** `reroll()` now scores each new die with the count operators (`#s`, `#f`, `#cs`, `#cf`, with `=`, `<`, `>`, `<=`, `>=` or the default target) that looked at the die it replaces. Each pool and each branch keeps its own rules: in `(2d6#s6) + (2d6#s>=5)` or `"Base": 2d6#s6, "Skill": 2d6#s>=5` a new 5 is a success only in the second pool. A second push scores its new dice the same way. This removes the "re-rolled dice are not scored" limitation of 8.0.0; clients no longer need to score pushed dice themselves.
- `RolledDie.scoreRules`: the scoring count operators that looked at a die, innermost first, matched or not, as `DieScoreRule` objects (`countType`, `comparison`, `target`, with `matches()` and `score()`). Copies of a die keep its rules. Not part of equality or `toJson()`.
- `rerollableDice(summary, lockWhere: ...)`: the dice `reroll()` would re-roll with the same lock predicate. Use it to tell whether a roll can be pushed, or to roll the replacements elsewhere and feed them in through `PreRolledDiceRoller`.
- New public types `DieScoreRule` and `CountComparison`; new optional `scoreRules` parameter on `RolledDie` and `RolledDie.copyWith`; new `RolledDie.withScoreRule`.

## What a push does with operators that change dice
Only scoring is applied again. Everything else is unchanged from 8.0.x:
- **Clamp** (`(2d6#s6)c<5`): the new die keeps the face it rolled and is not clamped. It is scored by the rules of the die it replaces.
- **Drop / keep** (`(4d6kh3)#s>=5`): the kept dice re-roll in place and are scored by the count above the drop. Dropped dice stay dropped and nothing is dropped again.
- **Reroll** (`(3d6#s6)r1`): the new die is not re-rolled again, even if it shows the reroll face.
- **Explode / compound / penetrate**: a new die does not explode. A die an explosion added is re-rolled like any other die. It carries only the rules of counts written after the explosion: in `(2d6#s>=5)!` it has none, in `2d6!#s>=5` it is scored.
- **Sort**: a new die stays in the position of the die it replaces.
- Constants (`+3`, a plain `#` count, `*`, totals, each side of an unlabeled `,`) are never re-rolled.

## Notes
- No change to how a formula rolls: totals, flags, counts, order, and errors are the same as 8.0.1.
- A scoring count now returns a copy of each die it did not match (it used to pass the same object through), so that the die can carry its rule. The copy is equal to the original.

## 8.0.1

## 🛠️ Bug fixes
- Reject formulas that end with a dangling `+`, `-`, `*`, or `,` (for example `2d6+`) with a `FormatException` instead of rolling them. Empty groups and labels such as `2d6+()`, `{}`, and `"Damage":` are rejected the same way. Signed operands such as `-1`, `+3`, and `2d6+-1` still parse.

## 8.0.0

## ⚠️⚠️ Breaking changes ⚠️⚠️

- `roll()` and all AST evaluation are now fully async (`Future<RollSummary>`)
- `RollResult.results` and `RollResult.discarded` are now `IList<RolledDie>` (immutable)
- `DiceExpression.create()` accepts a `DiceRoller` via the `roller:` named parameter instead of a positional `Random`
- `RollSummary` replaces the old metadata map with structured fields: `results`, `discarded`, `groups`, `detailedResults`
- Upgraded `petitparser` from ^6.1.0 to ^7.0.2

## 📈 Enhancements
- **Labeled groups:** `"Attack": 2d6, "Damage": 1d8` -- comma-separated labeled expressions produce `GroupResult` objects via `RollSummary.groups`
- **Tags:** `2d6 @type=fire @source=spell` -- attach key-value metadata to expressions, harvested into `GroupResult.tags`
- **Named die types:** `DiceExpression.registerDieType('fate', [-1,-1,0,0,1,1])` then use `4dfate` in expressions
- **Pluggable dice roller:** `DiceRoller` abstract class with three implementations:
  - `RNGRoller` -- wraps `Random` (default)
  - `PreRolledDiceRoller` -- feed in physical/external dice results
  - `CallbackDiceRoller` -- async on-demand prompts (3D dice, Bluetooth, manual entry)
- **Push/reroll:** `reroll(summary, lockWhere: ..., roller: ...)` re-rolls unlocked dice, preserving locked dice and group structure. Supports multi-push.
- **RolledDie enrichment:** `groupLabel`, `locked`, `totaled` fields. `toJson()` now includes `totaled`.
- **GroupResult:** per-group `total`, `successCount`, `failureCount`, `critSuccessCount`, `critFailureCount` (computed lazily), `discarded`, and `tags`
- **Immutable tags:** `RollResult.tags` and `GroupResult.tags` are now `Map.unmodifiable()`
- **Penetrating dice:** `4d6p` syntax

## 🛠️ Bug fixes
- `CommaOp.hasLabels` now checks both `.results` and `.discarded`, fixing a bug where all-discarded labeled groups lost their group identity
- `GroupResult` stats converted from redundant stored fields (6x `IList` wrapping) to lazy getters
- Removed dead `.plus()` from tag postfix parser -- `ExpressionBuilder.star()` handles multi-tag repetition

## 7.1.1
## 🛠️ Bug fixes
- fix typo in readme


## 7.1.0

## 📈 Enhancements
- upgrade to dart 3.6.0
- add roll notation to support defining your own values. `1d[val1,val2,val3]`
  For example, to roll 2 dice of primes under 20, use: `2d[2,3,5,7,11,13,17,19]` 


## 7.0.3

## 🛠️ Bug fixes
- Previously, `4d6 + 3d6 #s #f` would only count success/failures of the 3d6 rolls, since counting
  had higher priority than the plus operation. You could workaround that with parens `(4d6 + 3d6) #s #f`
  In 7.0.3 and later, the counting operations now have the lowest priority.

## 7.0.2
- remove demo code accidentally added

## 7.0.1
- remove direct dependency on `meta`

## 7.0.0

## ⚠️⚠️ Breaking changes ⚠️⚠️

The roll results have changed significantly. Now, there's a RollSummary object that includes
a tree of results from evaluating the dice expression. See the README for examples of how to
traverse the graph.

## 📈 Enhancements
- new API for registering roll listeners. see README.md
- analysis cleanup and dep upgrades

## 🛠️ Bug fixes
- propagate the roll metadata up to the top of the graph


## 6.0.2
- more readme fixes
- cleanup error handling / exceptions

## 6.0.1
- fix deprecation
- minor readme language changes

## 6.0.0
- dart 3.0 requirement
- upgrade deps

## 5.1.5
- clean up example documenation in README.md

## 5.1.4
- upgrade deps (lint)

## 5.1.3
- transfer repository to Adventuresmith org

## 5.1.2
- fix error messages with extraneous `'`
- make examples in README less abstract
- add method for json encoding roll result

## 5.1.1
- add syntax for exploding/compounding/reroll once
  - `4d6 !o`
  - `4d6 !!o`
  - `4d6 ro`
- add syntax for success, failure, as well as crit success & failure.
  - `4d6 #s=6`
  - plain `#` counts results and transforms the expression from rolls into a count.
  - but `#s`, `#f`, `#cs`, `#cf` only add metadata to the roll result, and can be chained together.
    - `9d6! -= 3 #s>=5#f1#cs` -- roll 9d6 with exploding, drop any threes, count >=5 as success, 1s as failures, and 6 as critical success

## 5.1.0
- make RollResult aggregate _all_ results for whole AST

## 5.0.0
- add compounding dice: `5d6!!`
- add keep high/low: `2d20k`
- add reroll: `10d4 r<=2`
- allow exploding/compounding dice to have an rhs expression (>=,<=,=,<,>)
- remove `!!` as 'limited explosion' (make it compounding, like Roll20 dice notation)
- fix syntax for exploding dice (2d6!, not 2d!6). 
- remove exploding method from DiceRoller -- now it's part of the AST. 
- dice rolls return RollResult
- clean up redundant parser config

## 4.1.0
- cleanup examples
- add syntax for `>=` and `<=` for counts, drop, clamp
- remove redundancy in parser defintion

## 4.0.6
- allow subtraction

## 4.0.5
- remove unused dev dependency

## 4.0.4
- fix typo in unit test

## 4.0.3
- increase test coverage -- test rollN and stats.

## 4.0.1
- add github actions, remove circleci
- add codecov

## 4.0.0
- cleanup petitparser usage -- generate AST so that parsing the dice expression can be separate from rolling dice.

## 3.1.0
- remove subtraction
- clean up add/mult -- don't collapse lists to ints
  - `[1,4,5] + 2` => `[1,4,5,2]`
  - `[1,4,5] * 2` => `[2,8,10]`
- remove subtraction -- like division, too many corner cases
- clean up error handling -- throw less often, less complex if/else statements.

## 3.0.3
- update linter and fix analysis 

## 3.0.2
- fix circleci build

## 3.0.1
- minor analysis cleanup (dead code)

## 3.0.0
- upgrade deps & null safety
- more error handling

## 2.0.1
- downgrade petitparser

## 2.0.0
- library upgrades including sdk >2.7.0

## 1.4.2
- use unmodifiable view return types

## 1.4.1
- fix return types of stats objects

## 1.4.0
- replace use of stats library w/ implementation of welford's algorithm.
  see http://alias-i.com/lingpipe/docs/api/com/aliasi/stats/OnlineNormalEstimator.html
- make DiceParser.rollN an async generator returning stream of results

## 1.3.6
- allow lowercase for `-H`, `-L`, `C>`, `C<`

## 1.3.5
- back off petitparser dependency -- back off to 2.2.1,
  so that we don't have dependency on Dart 2.3.0
  (current stable flutter is 2.3.0-dev)

## 1.3.4
- make code more idiomatic

## 1.3.3
- make log fields non-public

## 1.3.2
- upgrade mockito dep

## 1.3.0
- add drop equals/less-than/greater-than
- add cap/clamp
- add counting operation
- add exploding dice

## 1.2.2
- more logging and error handling cleanup

## 1.2.1
- more logging and error handling cleanup

## 1.2.0
- add dice stats to the parser
- logging & error handling cleanup

## 1.1.2
- more tests and cleanup examples

## 1.1.1
- fix typo in readme

## 1.1.0
- add drop high/low parsing

## 1.0.2
- fix readme example

## 1.0.1
- fix readme issues

## 1.0.0
- bump min dart SDK to 2.2.2
- cleanup parser code
- cleanup analysis problems
- add percentile and D66 dice
- handle missing A or X in AdX
- flesh out API docs

## 0.2.2
- reformat

## 0.2.1
- upgrade some dependencies

## 0.2.0
- upgrade to dart 2

## 0.1.2

- move args to dev_dependency, since it's just for the example

## 0.1.1

- added contributing/code-of-conduct docs

## 0.1.0

- change DiceRoller to output information about individual rolls, instead of just returning the sum.

## 0.0.6

- remove dependency on quiver, since not heavily using it

## 0.0.5

- various fixes as I figure out what I'm doing with Dart
- empty/null checking with quiver.strings

## 0.0.1

- Initial version, created by Steve Christensen
