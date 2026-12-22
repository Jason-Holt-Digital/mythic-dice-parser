import 'dart:collection';
import 'dart:math';

import 'package:fast_immutable_collections/fast_immutable_collections.dart';

import 'package:mythic_dice_parser/src/enums.dart';
import 'package:mythic_dice_parser/src/named_die.dart';
import 'package:mythic_dice_parser/src/roll_result.dart';
import 'package:mythic_dice_parser/src/rolled_die.dart';
import 'package:mythic_dice_parser/src/utils.dart';

/// Abstract interface for producing die values: random, or from outside
/// (physical dice, a 3D dice engine).
///
/// The parser checks what a roller returns. A roll fails with a [RangeError]
/// when there is not one value for each die or a value is not a face of the
/// die.
abstract class DiceRoller {
  /// minimum dice to roll (0)
  static const minDice = 0;

  /// maximum dice to allow to be rolled (1k)
  static const maxDice = 1000;

  /// minimum sides of dice (2)
  static const minSides = 2;

  /// maximum sides of dice (100k)
  static const maxSides = 100000;

  /// default limit for rerolls/exploding/compounding to avoid getting stuck in loop
  static const defaultRerollLimit = 1000;

  /// Default fudge die face values.
  static const defaultFudgeVals = [-1, -1, 0, 0, 1, 1];

  /// return an Stream of ints. length == ndice, range: [min,nsides]
  /// duplicates allowed.
  Stream<int> roll({
    required int ndice,
    required int nsides,
    int min = 1,
    DieType dieType = DieType.polyhedral,
  });

  /// return an Stream of results selected from the given vals. length == ndice.
  /// results should be selected at random from vals.
  /// duplicates are allowed.
  Stream<T> rollVals<T>(
    int ndice,
    List<T> vals, {
    DieType dieType = DieType.polyhedral,
  });

  /// Rolls [ndice] of [die]. Each value is the position of a face in
  /// [NamedDie.faces], from 1 to the number of faces, and not the number on
  /// that face: two faces can have the same number or none.
  ///
  /// By default this rolls a plain die with as many sides. Override it to
  /// show a player which die to roll and what its faces are.
  Stream<int> rollFaces(int ndice, NamedDie die) =>
      roll(ndice: ndice, nsides: die.faces.length);
}

/// A [DiceRoller] that consumes a fixed sequence of pre-rolled values.
///
/// This is useful when dice are rolled externally (physical dice, 3D dice, etc)
/// and you want to feed those results into the parser to produce a normal
/// `RollSummary` and detailed result tree.
///
/// Values are consumed in the order the parser requests rolls. If the parser
/// requests more values than are available, a
/// [PreRolledDiceRollerExhaustedException] is thrown.
final class PreRolledDiceRollerExhaustedException implements Exception {
  /// Creates the exception with a descriptive [message].
  const new(this.message);

  /// The error message.
  final String message;

  @override
  String toString() => message;
}

/// A [DiceRoller] that consumes pre-rolled values in order. Values left over
/// after the roll are ignored.
final class PreRolledDiceRoller extends DiceRoller {
  /// Creates a roller that yields [values] in sequence.
  new(Iterable<int> values) : _values = Queue<int>.of(values);

  final Queue<int> _values;

  int _nextValue() {
    if (_values.isEmpty) {
      throw const PreRolledDiceRollerExhaustedException(
        'PreRolledDiceRoller ran out of values. '
        'The expression requested more dice rolls than were provided.',
      );
    }
    return _values.removeFirst();
  }

  @override
  Stream<int> roll({
    required int ndice,
    required int nsides,
    int min = 1,
    DieType dieType = DieType.polyhedral,
  }) async* {
    RangeError.checkValueInInterval(
      ndice,
      DiceRoller.minDice,
      DiceRoller.maxDice,
      'ndice',
    );
    RangeError.checkValueInInterval(
      nsides,
      DiceRoller.minSides,
      DiceRoller.maxSides,
      'nsides',
    );

    final max = min + nsides - 1;
    for (var i = 0; i < ndice; i++) {
      final value = _nextValue();
      RangeError.checkValueInInterval(value, min, max, 'preRolledValue');
      yield value;
    }
  }

  @override
  Stream<T> rollVals<T>(
    int ndice,
    List<T> vals, {
    DieType dieType = DieType.polyhedral,
  }) async* {
    RangeError.checkValueInInterval(
      ndice,
      DiceRoller.minDice,
      DiceRoller.maxDice,
      'ndice',
    );

    if (T != int) {
      throw UnsupportedError(
        'PreRolledDiceRoller only supports rollVals for int values.',
      );
    }

    final allowed = vals.cast<int>();
    for (var i = 0; i < ndice; i++) {
      final value = _nextValue();
      if (!allowed.contains(value)) {
        throw RangeError.value(
          value,
          'preRolledValue',
          'Value is not in the allowed set: $allowed',
        );
      }
      yield value as T;
    }
  }
}

/// A [DiceRoller] that delegates roll requests to callbacks.
///
/// This is intended for advanced use cases like interactive dice prompts or
/// integrations with 3D dice engines that can produce results on demand.
final class CallbackDiceRoller extends DiceRoller {
  /// Creates a roller that delegates to the provided callbacks.
  new({
    required this.rollCallback,
    required this.rollValsCallback,
    this.rollFacesCallback,
  });

  /// Callback invoked for standard die rolls.
  final Future<List<int>> Function({
    required int ndice,
    required int nsides,
    required int min,
    required DieType dieType,
  })
  rollCallback;

  /// Callback invoked for custom-values rolls.
  final Future<List<T>> Function<T>(
    int ndice,
    List<T> vals, {
    required DieType dieType,
  })
  rollValsCallback;

  /// Callback invoked for named dice, which gives the position of a face for
  /// each die (see [DiceRoller.rollFaces]). Without it, [rollCallback] is
  /// asked for a plain die with as many sides.
  final Future<List<int>> Function(int ndice, NamedDie die)? rollFacesCallback;

  @override
  Stream<int> roll({
    required int ndice,
    required int nsides,
    int min = 1,
    DieType dieType = DieType.polyhedral,
  }) async* {
    final results = await rollCallback(
      ndice: ndice,
      nsides: nsides,
      min: min,
      dieType: dieType,
    );
    yield* Stream<int>.fromIterable(results);
  }

  @override
  Stream<T> rollVals<T>(
    int ndice,
    List<T> vals, {
    DieType dieType = DieType.polyhedral,
  }) async* {
    final results = await rollValsCallback<T>(ndice, vals, dieType: dieType);
    yield* Stream<T>.fromIterable(results);
  }

  @override
  Stream<int> rollFaces(int ndice, NamedDie die) async* {
    final callback = rollFacesCallback;
    if (callback == null) {
      yield* super.rollFaces(ndice, die);
    } else {
      yield* Stream<int>.fromIterable(await callback(ndice, die));
    }
  }
}

/// A [DiceRoller] backed by a [Random] number generator.
class RNGRoller extends DiceRoller {
  /// Creates a roller using [random], defaulting to [Random.secure].
  new([Random? random]) : _random = random ?? Random.secure();

  final Random _random;

  /// select ndice random items from the list of values. duplicates are possible
  Iterable<T> selectNFromVals<T>(int ndice, List<T> vals) => [
    for (var i = 0; i < ndice; i++) vals[_random.nextInt(vals.length)],
  ];

  /// return an iterable of ndice random integer values in range [min,nsides]
  Iterable<int> selectN({
    required int ndice,
    required int nsides,
    int min = 1,
  }) => [for (int i = 0; i < ndice; i++) _random.nextInt(nsides) + min];

  @override
  Stream<int> roll({
    required int ndice,
    required int nsides,
    int min = 1,
    DieType dieType = DieType.polyhedral,
  }) async* {
    RangeError.checkValueInInterval(
      ndice,
      DiceRoller.minDice,
      DiceRoller.maxDice,
      'ndice',
    );
    RangeError.checkValueInInterval(
      nsides,
      DiceRoller.minSides,
      DiceRoller.maxSides,
      'nsides',
    );
    for (final i in selectN(ndice: ndice, nsides: nsides, min: min)) {
      yield i;
    }
  }

  @override
  Stream<T> rollVals<T>(
    int ndice,
    List<T> vals, {
    DieType dieType = DieType.polyhedral,
  }) async* {
    RangeError.checkValueInInterval(
      ndice,
      DiceRoller.minDice,
      DiceRoller.maxDice,
      'ndice',
    );
    for (final i in selectNFromVals(ndice, vals)) {
      yield i;
    }
  }
}

/// A dice roller for standard polyhedral dice, fudge dice, etc.
class DiceResultRoller with LoggingMixin {
  /// Constructs a dice roller
  new([DiceRoller? r]) : _diceRoller = r ?? RNGRoller(Random.secure());

  final DiceRoller _diceRoller;

  /// The values of [rolled], which must be one face of [die] for each of
  /// [ndice] dice. Every [DiceRoller] is checked here, because its values can
  /// come from a player or a device.
  static Future<List<int>> _faces(
    Stream<int> rolled, {
    required int ndice,
    required String die,
    required bool Function(int value) isFace,
  }) async {
    final values = await rolled.toList();
    if (values.length != ndice) {
      throw RangeError.value(
        values.length,
        'rolled values',
        'Expected $ndice values for $ndice$die',
      );
    }
    for (final value in values) {
      if (!isFace(value)) {
        throw RangeError.value(value, 'rolled value', 'Not a face of a $die');
      }
    }
    return values;
  }

  /// Re-rolls a single [rolledDie] using the same die type.
  Future<RollResult> reroll(RolledDie rolledDie, [String msg = '']) async {
    switch (rolledDie.dieType) {
      case DieType.polyhedral:
        return await roll(1, rolledDie.nsides, msg);
      case DieType.fudge:
        return await rollFudge(1, msg);
      case DieType.d66:
        return await rollD66(1, msg);
      case DieType.nvals:
        return switch (rolledDie.namedDie) {
          final die? => await rollFaces(1, die, msg),
          null => await rollVals(1, rolledDie.potentialValues, msg),
        };
      case DieType.singleVal:
        return RollResult(
          expression: rolledDie.result.toString(),
          opType: OpType.value,
          results: [RolledDie.singleVal(result: rolledDie.result)],
        );
    }
  }

  /// Rolls [ndice] D66 dice (two d6, read as tens+ones).
  Future<RollResult> rollD66(int ndice, [String msg = '']) async {
    final results = <RolledDie>[];
    final discarded = <RolledDie>[];
    for (var i = 0; i < ndice; i++) {
      final digits = await _faces(
        _diceRoller.roll(ndice: 2, nsides: 6, dieType: DieType.d66),
        ndice: 2,
        die: 'd6',
        isFace: (value) => value >= 1 && value <= 6,
      );
      logger.finest(() => 'roll ${ndice}D66 => $digits $msg');
      final tens = digits[0];
      final ones = digits[1];
      final total = tens * 10 + ones;
      final rolled = [
        ...digits.map(
          (i) => RolledDie.polyhedral(result: i, nsides: 6, discarded: true),
        ),
      ];
      discarded.addAll(rolled);
      results.add(RolledDie.d66(result: total, from: rolled));
    }
    logger.finest(
      () => 'roll ${ndice}D66 => $results {discarded: $discarded} $msg',
    );
    return RollResult(
      expression: toString(),
      opType: OpType.rollD66,
      results: results,
      discarded: discarded,
    );
  }

  /// Roll ndice of nsides and return results
  Future<RollResult> roll(int ndice, int nsides, [String msg = '']) async {
    // nextInt is zero-inclusive; add 1 so result will be in range 1-nsides
    final results = await _faces(
      _diceRoller.roll(ndice: ndice, nsides: nsides),
      ndice: ndice,
      die: 'd$nsides',
      isFace: (value) => value >= 1 && value <= nsides,
    );
    logger.finest(() => 'roll ${ndice}d$nsides => $results $msg');
    return RollResult(
      expression: '${ndice}d$nsides',
      opType: OpType.rollDice,
      results: [
        ...results.map((i) => RolledDie.polyhedral(result: i, nsides: nsides)),
      ],
    );
  }

  /// Roll N fudge dice, return results
  Future<RollResult> rollFudge(int ndice, [String msg = '']) async {
    final results = await _faces(
      _diceRoller.rollVals(
        ndice,
        DiceRoller.defaultFudgeVals,
        dieType: DieType.fudge,
      ),
      ndice: ndice,
      die: 'dF',
      isFace: DiceRoller.defaultFudgeVals.contains,
    );

    logger.finest(() => 'roll ${ndice}dF => $results $msg');

    return RollResult(
      expression: '${ndice}dF',
      opType: OpType.rollFudge,
      results: [...results.map((i) => RolledDie.fudge(result: i))],
    );
  }

  /// Rolls [ndice] of [die].
  Future<RollResult> rollFaces(
    int ndice,
    NamedDie die, [
    String msg = '',
  ]) async {
    final positions = await _faces(
      _diceRoller.rollFaces(ndice, die),
      ndice: ndice,
      die: 'd${die.name}',
      isFace: (value) => value >= 1 && value <= die.faces.length,
    );

    logger.finest(() => 'roll ${ndice}d${die.name} => $positions $msg');

    return RollResult(
      expression: '${ndice}d${die.name}',
      opType: OpType.rollVals,
      results: [
        for (final position in positions)
          RolledDie.named(die: die, position: position),
      ],
    );
  }

  /// Roll [ndice] with the given custom [sideVals].
  Future<RollResult> rollVals(
    int ndice,
    IList<int> sideVals, [
    String msg = '',
  ]) async {
    final results = await _faces(
      _diceRoller.rollVals(
        ndice,
        sideVals.toList(growable: false),
        dieType: DieType.nvals,
      ),
      ndice: ndice,
      die: 'd${sideVals.toString(false)}',
      isFace: sideVals.contains,
    );

    logger.finest(
      () => 'roll ${ndice}d${sideVals.toString(false)} => $results $msg',
    );

    return RollResult(
      expression: '${ndice}d$sideVals',
      opType: OpType.rollVals,
      results: [
        ...results.map(
          (i) => RolledDie(
            result: i,
            nsides: sideVals.length,
            dieType: DieType.nvals,
            potentialValues: sideVals,
          ),
        ),
      ],
    );
  }
}
