import 'package:mythic_dice_parser/src/ast_core.dart';
import 'package:mythic_dice_parser/src/ast_dice.dart';
import 'package:mythic_dice_parser/src/ast_ops.dart';
import 'package:mythic_dice_parser/src/dice_expression.dart';
import 'package:mythic_dice_parser/src/dice_roller.dart';
import 'package:mythic_dice_parser/src/named_die.dart';
import 'package:mythic_dice_parser/src/push_lock.dart';
import 'package:petitparser/petitparser.dart';

/// Characters that can start an arithmetic operand: an integer, a die
/// (`d6`, `dF`, `D66`, ...), or a parenthesized/aggregate group.
final Parser<String> _operandStart = pattern('0-9dD({');

/// Characters that can start a non-empty expression: any arithmetic operand,
/// a label, or a signed value such as `-1`.
final Parser<String> _expressionStart = pattern('0-9dD({"+-');

/// Matches [token] only when a non-empty expression follows it.
///
/// The primitive number parser accepts an empty string so that dice
/// modifiers can omit their count (`d6`, `4d6kh`). Commas, groups, and
/// labels must not inherit that, or `2d6,`, `2d6+()`, and `"Damage":` would
/// parse around an empty value. Each group and label applies the same rule
/// to its own content, so emptiness cannot hide inside nesting.
Parser<T> _followedByExpression<T>(Parser<T> token) =>
    token.skip(after: _expressionStart.and());

/// An arithmetic operator and the optional sign of its right operand.
typedef _ArithmeticOperator = ({String name, String? sign});

/// Matches an arithmetic [operator], an optional sign, and then requires an
/// operand, so `2d6+-1` parses while `2d6+` and `2d6+-` do not.
Parser<_ArithmeticOperator> _arithmeticOperator(Parser<String> operator) =>
    seq2(
      operator.trim(),
      pattern('+-').trim().optional(),
    ).skip(after: _operandStart.and()).map((v) => (name: v.$1, sign: v.$2));

/// Applies the optional [sign] to [operand] the same way a leading sign is
/// parsed (`-1` is `<empty> - 1`).
DiceExpression _signed(String? sign, DiceExpression operand) => switch (sign) {
  '-' => SubOp('-', SimpleValue(''), operand),
  '+' => AddOp('+', SimpleValue(''), operand),
  _ => operand,
};

bool _isValidTag(String key, String value) => switch (key) {
  'push' => (int.tryParse(value) ?? 0) >= 1,
  'lock' => PushLock.fromTag(value) != null,
  _ => true,
};

/// Builds the PetitParser grammar for dice expressions that can roll the
/// named [dice].
Parser<DiceExpression> parserBuilder(
  DiceResultRoller roller,
  Map<String, NamedDie> dice,
) {
  final builder = ExpressionBuilder<DiceExpression>()
    // numbers
    ..primitive(
      digit()
          .star()
          .flatten(message: 'integer expected')
          .trim()
          .map(SimpleValue.new),
    )
    // parens & curlies
    ..wrapper(
      _followedByExpression(char('(').trim()),
      char(')').trim(),
      (left, value, right) => value,
    )
    ..wrapper(
      _followedByExpression(char('{').trim()),
      char('}').trim(),
      (left, value, right) => AggregateOp(value),
    );
  // special dice handling need to have higher precedence than 'd'
  builder.group()
    ..postfix(string('dF').trim(), (a, op) => FudgeDice(op, a, roller))
    ..postfix(string('D66').trim(), (a, op) => D66Dice(op, a, roller))
    ..postfix(string('d%').trim(), (a, op) => PercentDice(op, a, roller))
    ..postfix(
      seq4(
        char('d').trim(),
        char('[').trim(),
        (char('-').optional() & digit().plus())
            .flatten()
            .plusSeparated(char(',').trim())
            .trim(),
        char(']').trim(),
      ),
      (a, op) => CSVDice(op.toString(), a, roller, op.$3),
    )
    ..postfix(
      seq4(
        char('d').trim(),
        digit().plus().flatten().trim(),
        char('p').trim(),
        digit().plus().optional().flatten().trim(),
      ),
      (a, op) => PenetratingDice(
        op.toString(),
        a,
        roller,
        nsides: op.$2,
        nsidesPenetration: op.$4,
      ),
    )
    ..postfix(
      // Only lowercase names, because string('dF') is tried first and would
      // take the start of a name such as 'Fire'. A word of only ds is not a
      // name: `2dd%` is `2d(1d%)`.
      seq2(
        char('d').trim(),
        lowercase().plus().flatten().token().trim(),
      ).where((v) => v.$2.value.contains(RegExp('[^d]'))),
      (a, op) {
        final name = op.$2;
        final die = dice[name.value];
        if (die == null) {
          throw FormatException(
            "No die is named '${name.value}'",
            name.buffer,
            name.start,
          );
        }
        return NamedDice(op.toString(), a, roller, die);
      },
    );
  builder.group().left(
    char('d').trim(),
    (a, op, b) => StdDice(op, a, b, roller),
  );

  // compounding dice (has to be in separate group from exploding)
  builder.group().left(
    (string('!!') &
            pattern('o').optional() &
            pattern('<>').optional() &
            char('=').optional())
        .flatten()
        .trim(),
    (a, op, b) =>
        CompoundingDice(op.toLowerCase(), foldSubtractions(a), b, roller),
  );
  builder.group()
    // reroll & reroll once
    ..left(
      (pattern('rR') &
              pattern('oO').optional() &
              pattern('<>').optional() &
              char('=').optional())
          .flatten()
          .trim(),
      (a, op, b) =>
          RerollDice(op.toLowerCase(), foldSubtractions(a), b, roller),
    )
    // Exploding on a symbol. It comes before the number form, which would take
    // the `!`, and refuses the target that form can have.
    ..left(
      seq2(
        (char('!') & pattern('oO').optional()).flatten().trim(),
        seq3(
          char('"'),
          pattern('^"').star().flatten(),
          char('"'),
        ).map((v) => v.$2).trim(),
      ).skip(after: (_operandStart | string('!!')).not()),
      (a, op, b) => ExplodingDice(
        op.$1.toLowerCase(),
        foldSubtractions(a),
        b,
        roller,
        symbol: op.$2,
      ),
    )
    // exploding
    ..left(
      (char('!') &
              pattern('oO').optional() &
              pattern('<>').optional() &
              char('=').optional())
          .flatten()
          .trim(),
      (a, op, b) =>
          ExplodingDice(op.toLowerCase(), foldSubtractions(a), b, roller),
    )
    // cap/clamp >,<
    ..left(
      (pattern('cC') & pattern('<>').optional()).flatten().trim(),
      (a, op, b) => ClampOp(op.toLowerCase(), foldSubtractions(a), b),
    )
    // drop >=,<=,>,<
    ..left(
      (char('-') & pattern('<>') & char('=').optional()).flatten().trim(),
      (a, op, b) => DropOp(op.toLowerCase(), foldSubtractions(a), b),
    )
    ..left(
      (string('-=')).flatten().trim(),
      (a, op, b) => DropOp(op.toLowerCase(), foldSubtractions(a), b),
    )
    // drop(-) low, high
    ..left(
      (char('-') & pattern('lLhH')).flatten().trim(),
      (a, op, b) => DropHighLowOp(op.toLowerCase(), foldSubtractions(a), b),
    )
    // keep low/high
    ..left(
      (pattern('k') & pattern('lLhH').optional()).flatten().trim(),
      (a, op, b) => DropHighLowOp(op.toLowerCase(), foldSubtractions(a), b),
    );

  // count >=, <=, <, >, =, and #s, #cs, #f, #cf: (critical) successes and
  // failures. The target is only the number right after the operator, so
  // `2d6#s6 - 2d6#s6` subtracts two scored pools. A number that starts dice
  // (`-2d6`) is not a target. Without a comparison, a plus is not part of the
  // target: `4d6#s+6` adds 6 to the total, and `4d6#s>=+6` counts the 6s.
  Parser<(String, String?)> count(Parser<void> comparison, String signs) =>
      seq2(
        (char('#') &
                char('c').optional() &
                pattern('sf').optional() &
                comparison)
            .flatten()
            .trim(),
        (pattern(signs).optional() & digit().plus())
            .flatten()
            .trim()
            .skip(after: pattern('dD').not())
            .optional(),
      );
  builder.group()
    ..postfix(
      [
        count(pattern('<>') & char('=').optional() | char('='), '+-'),
        count(epsilon(), '-'),
      ].toChoiceParser(),
      (a, op) => CountOp(
        op.$1.toLowerCase(),
        foldSubtractions(a),
        SimpleValue(op.$2 ?? ''),
      ),
    )
    ..postfix(
      (char('s') & char('d').optional()).flatten().trim(),
      (a, op) => SortOp(op.toLowerCase(), a),
    );
  builder.group().left(
    _arithmeticOperator(char('*')),
    (a, op, b) => MultiplyOp(op.name, a, _signed(op.sign, b)),
  );
  builder.group()
    ..left(
      _arithmeticOperator(char('+')),
      (a, op, b) => AddOp(op.name, a, _signed(op.sign, b)),
    )
    ..left(
      _arithmeticOperator(char('-')),
      (a, op, b) => SubOp(op.name, a, _signed(op.sign, b)),
    );
  // Labels, tags, and comma — lower precedence than count/sort so that
  // each sub-expression gets scored before comma joins them.
  builder.group()
    ..prefix(
      _followedByExpression(
        seq3(
          char('"'),
          pattern('^"').star().flatten(),
          string('":').trim(),
        ).map((v) => v.$2),
      ),
      LabelOp.new,
    )
    ..postfix(
      seq4(
        char('@'),
        letter().plus().flatten(),
        char('='),
        pattern('^ ,)}').plus().flatten(),
      ).trim().where((tag) => _isValidTag(tag.$2, tag.$4)).plus(),
      (a, tags) => TagOp(a, {for (final tag in tags) tag.$2: tag.$4}),
    )
    ..left(
      _followedByExpression(char(',').trim()),
      (a, op, b) => CommaOp(op, a, b),
    );
  return builder.build().end();
}
