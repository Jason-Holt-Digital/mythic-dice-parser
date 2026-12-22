import 'package:mythic_dice_parser/src/ast_core.dart';
import 'package:mythic_dice_parser/src/ast_dice.dart';
import 'package:mythic_dice_parser/src/ast_ops.dart';
import 'package:mythic_dice_parser/src/dice_expression.dart';
import 'package:mythic_dice_parser/src/enums.dart';
import 'package:mythic_dice_parser/src/named_die.dart';

/// A named die in a formula: whether a label is around it, and whether the
/// formula rolls [none] of it because its count is a literal 0, as in `0dring`.
typedef DieInFormula = ({NamedDie die, bool labeled, bool none});

/// The named dice that [expression] leaves as single dice in its results.
///
/// Throws a [FormatException] when an operator in [expression] cannot work
/// with the faces of a die: it needs a number that a face does not have, or
/// it would turn dice that show symbols into one number.
Iterable<DieInFormula> checkNamedDice(DiceExpression expression) {
  Never refuse(String message) =>
      throw FormatException(message, expression.toString());

  /// The dice of [operand], which [operator] reads as numbers. With
  /// [numbersOnly], it also has no meaning for a symbol: it subtracts the
  /// dice, or makes one number of them.
  Iterable<DieInFormula> numbered(
    DiceExpression operand,
    String operator, {
    bool numbersOnly = false,
  }) {
    final dice = checkNamedDice(operand);
    for (final (:die, labeled: _, none: _) in dice) {
      if (_lacksNumber(die)) {
        refuse(
          "'$operator' needs a number on every face, "
          "and the die '${die.name}' has a face without one",
        );
      }
      if (numbersOnly && _hasSymbols(die)) {
        refuse(
          "'$operator' works with numbers only, "
          "and the die '${die.name}' has symbols",
        );
      }
    }
    return dice;
  }

  switch (expression) {
    case NamedDice(:final left, :final die):
      numbered(left, 'd', numbersOnly: true);
      final none = left is SimpleValue && int.tryParse(left.value) == 0;
      return [(die: die, labeled: false, none: none)];
    case StdDice(:final left, :final right):
      numbered(left, 'd', numbersOnly: true);
      numbered(right, 'd', numbersOnly: true);
      return const [];
    case UnaryDice(:final left):
      numbered(left, 'd', numbersOnly: true);
      return const [];
    case CountOp(:final name, :final left, :final right, :final countType):
      if (countType != CountType.count) return numbered(left, name);
      // Without a target, `#` counts the dice whatever they show. A `#>`
      // without one fails when it is rolled.
      if (right case SimpleValue(value: '') when name == '#') {
        checkNamedDice(left);
      } else {
        numbered(left, name);
      }
      return const [];
    case SortOp(:final name, :final left):
      return numbered(left, name);
    case CompoundingDice(:final name, :final left, :final right):
      numbered(right, name, numbersOnly: true);
      return numbered(left, name, numbersOnly: true);
    case ExplodingDice(:final name, :final left, :final symbol?, :final limit):
      final dice = checkNamedDice(left);
      bool shows(DieFace face) => face.symbols.contains(symbol);
      if (!dice.any((d) => d.die.faces.any(shows))) {
        refuse("'$name' needs a die that can show that symbol");
      }
      for (final (:die, labeled: _, :none) in dice) {
        if (limit > 1 && !none && die.faces.every(shows)) {
          refuse(
            "'$name' would never end, because every face of the die "
            "'${die.name}' shows that symbol",
          );
        }
      }
      return dice;
    case DropOp(:final name, :final left, :final right) ||
        DropHighLowOp(:final name, :final left, :final right) ||
        ClampOp(:final name, :final left, :final right) ||
        RerollDice(:final name, :final left, :final right) ||
        ExplodingDice(:final name, :final left, :final right):
      numbered(right, name, numbersOnly: true);
      return numbered(left, name);
    case SubOp(:final name, :final left, :final right):
      return [
        ...numbered(left, name),
        ...numbered(right, name, numbersOnly: true),
      ];
    case MultiplyOp(:final name, :final left, :final right):
      numbered(left, name, numbersOnly: true);
      numbered(right, name, numbersOnly: true);
      return const [];
    case AddOp(:final left, :final right):
      return [...checkNamedDice(left), ...checkNamedDice(right)];
    case CommaOp(:final left, :final right):
      final dice = [...checkNamedDice(left), ...checkNamedDice(right)];
      for (final (:die, :labeled, none: _) in dice) {
        if (!labeled && (_lacksNumber(die) || _hasSymbols(die))) {
          refuse(
            'A comma adds up dice without a label, which would lose the faces '
            "of the die '${die.name}'. Add a label, or use + for one pool",
          );
        }
      }
      return dice;
    case LabelOp(:final left):
      return [
        for (final (:die, labeled: _, :none) in checkNamedDice(left))
          (die: die, labeled: true, none: none),
      ];
    case TagOp(:final left):
      return checkNamedDice(left);
    case AggregateOp(:final subexpression):
      numbered(subexpression, '{}', numbersOnly: true);
      return const [];
    default:
      return const [];
  }
}

bool _lacksNumber(NamedDie die) => die.faces.any((f) => f.number == null);

bool _hasSymbols(NamedDie die) => die.faces.any((f) => f.symbols.isNotEmpty);
