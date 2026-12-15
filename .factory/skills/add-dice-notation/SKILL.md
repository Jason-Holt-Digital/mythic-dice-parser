---
name: add-dice-notation
description: Add or change dice notation in mythic_dice_parser (a new modifier, die type, or operator such as `4d6xyz3`). Covers where the token goes in the PetitParser grammar, the AST node, tests with PreRolledDiceRoller, and the README and CLAUDE.md notation lists.
---

# Add dice notation

New notation touches four places: the grammar in `lib/src/parser.dart`, an AST node in `lib/src/ast_ops.dart` or `lib/src/ast_dice.dart`, tests in `test/dart_dice_parser_test.dart`, and the notation lists in `README.md` and `CLAUDE.md`. Read the "Gotchas" section of `CLAUDE.md` first.

## 1. Pick the precedence group

`parserBuilder` builds an `ExpressionBuilder`. Groups added earlier bind tighter. The order today:

1. Numbers, `( )`, and `{ }` (aggregate).
2. Special dice, postfix: `dF`, `D66`, `d%`, `d[...]`, `dNp` (penetrating), named dice (`dfate`).
3. Standard dice: `d`, left-associative.
4. Compounding: `!!`. It is its own group so `!` does not swallow it.
5. Modifiers, left-associative: `r`/`ro`, `!`/`!o`, `C<`/`C>`, `-<` `->` `-=` (drop), `-L`/`-H`, `k`/`kh`/`kl`.
6. Counting and sorting, postfix: `#`, `#s`, `#f`, `#cs`, `#cf`, `s`, `sd`.
7. `*`.
8. `+` and `-`.
9. Labels (`"Name": ...`), tags (`@key=value`), and `,`.

Within one group, parsers are tried in the order they are added, so a token that is a prefix of another must come after it. That is why `string('dF')` precedes the lowercase named-die parser.

Use `..left(...)` when the operator takes a right operand such as a target (`kh3`, `r<2`). The primitive number parser accepts an empty string, so the target is optional for free: `4d6kh` has an empty right side. Use `..postfix(...)` when it takes none.

Build the token with `pattern`, `char`, and `string`, then `.flatten().trim()`, and pass `op.toLowerCase()` to the node so `C<` and `c<` behave the same.

## 2. Wrap pool operands in `foldSubtractions`

An operator that reads its dice one by one (keep, drop, clamp, reroll, explode, count) must pass its left operand through `foldSubtractions(a)`. It turns the right side of each subtraction into one negative constant, so `(2d6 - 1d4)kh` reads the difference the way it reads `2d6 - 7`. Arithmetic, sort, and labels do not fold.

## 3. Write the AST node

- Extend `Unary` (no right operand), `Binary` (has a target), or `BinaryDice`/`UnaryDice` when the node rolls dice and needs the `DiceResultRoller`.
- In `eval()`, `await left()` and `await right()`. When a target is required, read it with `rhs.totalOrDefault(() => throw FormatException('Invalid <op> operation. Missing <op> target', toString(), toString().length))`, as `ClampOp` does.
- Never mutate a `RolledDie`. Build changed dice with `RolledDie.copyWith(d, ...)` and set the flag that explains the change (`discarded`, `clampHigh`, `reroll`, `exploded`, ...).
- Return `RollResult(expression: toString(), opType: ..., results: ..., discarded: lhs.discarded + newlyDiscarded, left: lhs, right: rhs)`. Keep `lhs.discarded`; dropping it loses history that `RollSummary` and push read.
- Add an `OpType` value in `lib/src/enums.dart` only for a new kind of operation, with a doc comment naming its syntax.
- Extra rolls go through `roller.reroll(die, '<reason>')`. `PreRolledDiceRoller` hands out values in request order, so tests must list values in the order the node asks for them.
- Push (`lib/src/push.dart`) re-applies only the `scoreRules` that `CountOp` records on each die. A new modifier is not re-run on pushed dice. If it must be, that is a design change; raise it before writing code.
- Export from `lib/mythic_dice_parser.dart` only if callers must name the new type.

## 4. Test it

Add tests to the matching `group(...)` in `test/dart_dice_parser_test.dart`:

- Exact values: `DiceExpression.create('4d6kh3', roller: PreRolledDiceRoller([6, 2, 1, 5])).roll()`, then assert `total`, `results`, and `discarded`.
- Seeded runs: the `seededRandTest(name, expr, total)` helper uses `Random(1234)`; its first d6 rolls are listed at the top of the file.
- Errors: a missing required target and malformed tokens must throw `FormatException` (`throwsFormatException`).
- A binary operator that needs an operand: add the dangling form (`'4d6xyz+'`) to the `dangling binary operators` list.
- Case: uppercase and lowercase spellings give the same total.
- Interaction: one case combined with `#s` counting and one inside a subtraction.

Test code runs in Chrome too, so do not import `dart:io`.

## 5. Document it

- `README.md`, section "Supported notation": one bullet per form, in the existing style (`` `4d6 C>5` -- ... ``).
- `CLAUDE.md`, section "Supported Dice Notation": add the shortest example.

## 6. Verify

```bash
dart format .
dart analyze --fatal-infos .
dart test --platform vm
dart run example/main.dart -r 42 -o json '<your expression>'
```

Read the JSON tree from the last command and confirm the node's `expression`, `opType`, and `discarded` dice are what you meant. Commit as `feat(parser): ...` (or `fix(parser): ...`) so Release Please picks it up.
