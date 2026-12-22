import 'package:mythic_dice_parser/src/ast_core.dart';
import 'package:mythic_dice_parser/src/ast_dice.dart';
import 'package:mythic_dice_parser/src/ast_ops.dart';
import 'package:mythic_dice_parser/src/dice_expression.dart';
import 'package:mythic_dice_parser/src/enums.dart';
import 'package:mythic_dice_parser/src/named_die.dart';

/// The named dice that [expression] leaves as single dice in its results,
/// each with whether a label is around it.
///
/// Throws a [FormatException] when an operator in [expression] cannot work
/// with the faces of a die: it needs a number that a face does not have, or
/// it would turn dice that show symbols into one number. Also when an operator
/// on named dice lacks its target.
Iterable<({NamedDie die, bool labeled})> checkNamedDice(
  DiceExpression expression,
) {
  Never refuse(String message) =>
      throw FormatException(message, expression.toString());

  /// The dice of [operand], which [operator] reads as numbers. With
  /// [numbersOnly], it also has no meaning for a symbol: it subtracts the
  /// dice, or makes one number of them.
  Iterable<({NamedDie die, bool labeled})> numbered(
    DiceExpression operand,
    String operator, {
    bool numbersOnly = false,
  }) {
    final dice = checkNamedDice(operand);
    for (final (:die, labeled: _) in dice) {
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

  /// The dice of [operand], which [operator] compares with [target]. Without
  /// a target, it fails only after the dice are rolled.
  Iterable<({NamedDie die, bool labeled})> compared(
    DiceExpression operand,
    String operator,
    DiceExpression target,
  ) {
    final dice = numbered(operand, operator);
    if (dice.isNotEmpty && target is SimpleValue && target.value.isEmpty) {
      refuse("'$operator' needs a number after it");
    }
    return dice;
  }

  switch (expression) {
    case NamedDice(:final left, :final die):
      numbered(left, 'd', numbersOnly: true);
      return [(die: die, labeled: false)];
    case StdDice(:final left, :final right):
      numbered(left, 'd', numbersOnly: true);
      numbered(right, 'd', numbersOnly: true);
      return const [];
    case UnaryDice(:final left):
      numbered(left, 'd', numbersOnly: true);
      return const [];
    case CountOp(:final name, :final left, :final right, :final countType):
      // Without a target, `#` counts the dice whatever they show.
      if (right case SimpleValue(value: '') when name == '#') {
        checkNamedDice(left);
        return const [];
      }
      final dice = const {'#', '#s', '#f', '#cs', '#cf'}.contains(name)
          ? numbered(left, name)
          : compared(left, name, right);
      return countType == CountType.count ? const [] : dice;
    case SortOp(:final name, :final left):
      return numbered(left, name);
    case CompoundingDice(:final name, :final left, :final right):
      numbered(right, name, numbersOnly: true);
      return numbered(left, name, numbersOnly: true);
    case DropOp(:final name, :final left, :final right) ||
        ClampOp(:final name, :final left, :final right) ||
        RerollDice(:final name, :final left, :final right):
      numbered(right, name, numbersOnly: true);
      return compared(left, name, right);
    case DropHighLowOp(:final name, :final left, :final right) ||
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
      for (final (:die, :labeled) in dice) {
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
        for (final (:die, labeled: _) in checkNamedDice(left))
          (die: die, labeled: true),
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
