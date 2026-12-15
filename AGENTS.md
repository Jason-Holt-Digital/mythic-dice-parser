# AGENTS.md

`mythic_dice_parser` is a Dart library that parses dice notation (`2d6+4`, `4d6!kh3`) into an AST and rolls it. It has no server, build step, environment variables, or local services. `CLAUDE.md` covers the architecture, AST classes, and parser gotchas in depth; read it before changing `lib/src/parser.dart`.

## Setup

- Dart SDK `>=3.14.0 <4.0.0` (see `pubspec.yaml`). `mise.toml` pins Dart 3.7, which is too old; use a newer SDK on your `PATH`.
- `dart pub upgrade --no-precompile` from the repository root installs dependencies. `pubspec.lock` is not committed.

## Commands

CI (`.github/workflows/dart.yml`) runs each of these exactly as written. `tool/check_agents_md.dart` fails CI when a command in this block is missing from the workflow or a path in this file no longer exists.

```bash ci
dart pub upgrade --no-precompile
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos .
dart run tool/check_agents_md.dart
dart test --platform vm
dart test --platform chrome
```

- `dart format .` applies formatting (80-character lines).
- `dart analyze` treats infos as errors. Lint rules come from `very_good_analysis` in `analysis_options.yaml`, with `strict-casts` and `strict-raw-types` on.
- Run one test while iterating: `dart test --platform vm test/dart_dice_parser_test.dart --plain-name 'arithmetic addition - 1+20'`.
- The Chrome run needs a local Chrome. Without one, the VM run is enough before pushing; CI runs both.
- Try an expression by hand: `dart run example/main.dart -r 42 '2d6+4'`. `-r` seeds the RNG and `-o json` prints the result tree.

## Layout

- `lib/mythic_dice_parser.dart`: public exports. Export only what callers need.
- `lib/src/parser.dart`: the PetitParser grammar (`parserBuilder`).
- `lib/src/ast_core.dart`, `lib/src/ast_dice.dart`, `lib/src/ast_ops.dart`: AST nodes. Each `eval()` returns an immutable `RollResult`.
- `lib/src/push.dart`: push/reroll, which re-applies only `RolledDie.scoreRules`.
- `test/`: tests. `example/`: the CLI and sample code. `doc/`: architecture spec and implementation plans.

## Testing

- Test files live in `test/` and end in `_test.dart`; `dart test` only discovers that pattern.
- Feed exact die values with `PreRolledDiceRoller([...])`, or use `RNGRoller(Random(1234))` for the seeded d6 sequence listed at the top of `test/dart_dice_parser_test.dart`. Never assert on unseeded rolls.
- Tests run on the VM and in Chrome, so test code must not import `dart:io`.
- A test that calls `DiceExpression.registerDieType` must clear the registry with `tearDown` or `addTearDown(DiceExpression.clearDieTypes)`.

## Commits and releases

- Use Conventional Commits (`feat:`, `fix:`, `feat!:`). Release Please reads them to bump `pubspec.yaml`, write `CHANGELOG.md`, and tag releases, so do not edit those by hand. See `.github/RELEASES.md`.
- The package is not published to a registry; consumers pin a git commit.

## Skills

- `.factory/skills/add-dice-notation/SKILL.md`: add or change dice notation end to end (grammar, AST node, tests, docs).

## Coding principles

- Validate unknown values once at the boundary that owns them. Pass typed values inward instead of repeating `typeof value === "object"` and property-existence checks. Do not defensively revalidate values already guaranteed by a schema, constructor, or internal type.
- Do not extract single-use helpers preemptively. Inline the logic at the call site unless the helper is reused, hides a genuinely complex boundary, or has a clear independent name that improves the caller.
- Before adding complexity for a speculative or vanishingly unlikely race or security edge case, explain the concrete failure mode, likelihood, and complexity cost to the user and get their buy-in. Do not silently expand scope for theoretical robustness.
- Test actual implementation, do not duplicate logic into tests
- Add comments for non-obvious constraints and surprising behavior, not for obvious assignments or control flow.
