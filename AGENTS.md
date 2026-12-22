# Mythic dice parser

A Dart library that parses and rolls dice notation such as `2d6+4`. `README.md` lists the notation, setup, and check commands. `doc/architecture-spec.md` explains why the design is the way it is.

- The package is not published. Apps depend on a git commit, so a release reaches them only when they change `ref`.
- CI fails on any analyzer info: run `dart analyze --fatal-infos .`. Tests must pass on both `--platform vm` and `--platform chrome`.
- Use Conventional Commits. Release Please writes the version, changelog, and tags, so do not edit those by hand.
- Export only what users need from `lib/mythic_dice_parser.dart`.
- Results are immutable. Use `IList`, not `List`, in result types.
- Use `PreRolledDiceRoller` for tests that need exact rolls. It uses values in the order the parser asks for them, and exploding or compounding dice use extra values.

## Traps

- A push (`push.dart`) is a preset of the step in `roll_step.dart`. A step scores each new die by the rules stored on the die it comes from. It does not run keep, drop, clamp, explode, or sort again.
- `RolledDie.from`, `scoreRules`, and `pushLock` are left out of `toJson()` on purpose. A die rebuilt from JSON has no scoring rules, so a later push leaves its new dice unscored.
- Do not add `scoreRules` or `pushLock` to `RolledDie.props`, or computed totals and counts to `GroupResult.props`.
- `CommaOp` decides at run time whether its dice belong to labeled groups. The check must look at both `.results` and `.discarded`, or a group whose dice were all dropped loses its label.
- Tags side by side (`@a=1 @b=2`) make one `TagOp`. A tag on the enclosing parentheses makes a second one, and the two are merged.
- Named dice must stay lowercase in the parser. `dF` is tried first, so a name starting with a capital F would be read as fudge dice.
- An operator that reads dice one by one (keep, drop, clamp, reroll, explode, count) must pass its left operand through `foldSubtractions` in `parser.dart`, and its result must have `tags: lhs.tags`, or a tag inside parentheses is lost.
- A new operator must be added to `checkNamedDice` in `named_dice_check.dart`, or it will silently accept dice whose faces have no number or whose symbols it loses.
- A roller answers for a `NamedDie` with the position of a face, not the number on it, also when the die has only numbers. `PreRolledDiceRoller([1])` gives a die with the faces -1, -1, 0, 0, 1, 1 a -1.
