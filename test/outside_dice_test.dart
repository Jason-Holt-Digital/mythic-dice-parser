import 'package:mythic_dice_parser/mythic_dice_parser.dart';
import 'package:test/test.dart';

/// Dice a player rolls on demand: each request takes the next faces.
class DiceTable {
  new(Iterable<int> faces) : _faces = [...faces];

  final List<int> _faces;

  /// What the player was asked to roll, such as `3d6`.
  final requests = <String>[];

  List<int> _take(int ndice) {
    final taken = _faces.sublist(0, ndice);
    _faces.removeRange(0, ndice);
    return taken;
  }

  bool get isEmpty => _faces.isEmpty;

  late final roller = CallbackDiceRoller(
    rollCallback:
        ({
          required ndice,
          required nsides,
          required min,
          required dieType,
        }) async {
          requests.add('${ndice}d$nsides');
          return _take(ndice);
        },
    rollValsCallback: <T>(ndice, vals, {required dieType}) async {
      requests.add(dieType == DieType.fudge ? '${ndice}dF' : '${ndice}d$vals');
      return _take(ndice).cast<T>();
    },
  );
}

/// A roller an app writes itself, which gives [faces] to every request.
class AppRoller extends DiceRoller {
  new(this.faces);

  final List<int> faces;

  @override
  Stream<int> roll({
    required int ndice,
    required int nsides,
    int min = 1,
    DieType dieType = DieType.polyhedral,
  }) => Stream.fromIterable(faces);

  @override
  Stream<T> rollVals<T>(
    int ndice,
    List<T> vals, {
    DieType dieType = DieType.polyhedral,
  }) => Stream.fromIterable(faces.cast<T>());
}

/// What to ask a player to roll for one die of [diceToRoll].
String requestFor(RolledDie die) => switch (die.dieType) {
  DieType.d66 => '2d6',
  DieType.fudge => '1dF',
  DieType.nvals => '1d${die.potentialValues.toList()}',
  DieType.polyhedral || DieType.singleVal => '1d${die.nsides}',
};

List<int> values(Iterable<RolledDie> dice) => [for (final d in dice) d.result];

DieAction explodeSixes(int index, RolledDie die) =>
    die.result == 6 && !die.exploded ? DieAction.rollAnother : DieAction.keep;

void main() {
  const formula = '"Skill": 4d6#s6, "Luck": 2d8 @lock=none';

  group('roll, choose, roll another, push', () {
    void expectOutcome(RollSummary pushed) {
      expect(values(pushed.results), [6, 6, 6, 1, 4]);
      expect(
        [for (final die in pushed.results) die.locked],
        [true, true, false, false, false],
      );
      expect(pushed.successCount, 3);
      expect(pushed.pushCount, 1);
      expect(pushed.groups?['Skill']?.total, 19);
      expect(pushed.groups?['Luck']?.total, 4);
    }

    test('with physical dice typed in before each step', () async {
      final rolled = await DiceExpression.create(
        formula,
        roller: PreRolledDiceRoller([2, 6, 3, 5, 7, 8]),
      ).roll();
      expect(values(rolled.results), [6, 2, 3, 5, 7, 8]);

      final chosen = await applyActions(
        rolled,
        (index, _) => {3, 5}.contains(index) ? DieAction.drop : DieAction.keep,
      );
      expect(values(chosen.results), [6, 2, 3, 7]);

      expect(diceToRoll(chosen, explodeSixes).map(requestFor), ['1d6']);
      final exploded = await applyActions(
        chosen,
        explodeSixes,
        roller: PreRolledDiceRoller([6]),
      );
      expect(values(exploded.results), [6, 6, 2, 3, 7]);

      expect(rerollableDice(exploded).map(requestFor), ['1d6', '1d6', '1d8']);
      expectOutcome(
        await reroll(exploded, roller: PreRolledDiceRoller([6, 1, 4])),
      );
    });

    test('with dice asked for on demand', () async {
      final table = DiceTable([2, 6, 3, 5, 7, 8, 6, 6, 1, 4]);

      final rolled = await DiceExpression.create(
        formula,
        roller: table.roller,
      ).roll();
      expect(table.requests, ['4d6', '2d8']);
      table.requests.clear();

      final chosen = await applyActions(
        rolled,
        (index, _) => {3, 5}.contains(index) ? DieAction.drop : DieAction.keep,
        roller: table.roller,
      );
      expect(table.requests, isEmpty);

      final exploded = await applyActions(
        chosen,
        explodeSixes,
        roller: table.roller,
      );
      expect(table.requests, ['1d6']);
      table.requests.clear();

      expectOutcome(await reroll(exploded, roller: table.roller));
      expect(table.requests, ['1d6', '1d6', '1d8']);
      expect(table.isEmpty, isTrue);
    });
  });

  test('a step asks for the dice diceToRoll lists, in that order', () async {
    final rolled = await DiceExpression.create(
      '"A": 3d10#s>=6 + 1D66, "B": 1dF + 1d[2,3,5,7] - 1d%',
      roller: PreRolledDiceRoller([2, 9, 4, 3, 5, -1, 7, 80]),
    ).roll();
    expect(values(rolled.results), [9, 2, 4, 35, -1, 7, -80]);
    DieAction action(int index, RolledDie _) => index == 1
        ? DieAction.keep
        : index.isEven
        ? DieAction.reroll
        : DieAction.rollAnother;
    final table = DiceTable([8, 1, 6, 2, 0, 3, 55]);

    final stepped = await applyActions(rolled, action, roller: table.roller);

    expect(table.requests, diceToRoll(rolled, action).map(requestFor));
    expect(table.requests, [
      '1d10',
      '1d10',
      '2d6',
      '1dF',
      '1d[2, 3, 5, 7]',
      '1d100',
    ]);
    expect(values(stepped.results), [8, 2, 1, 35, 62, 0, 7, 3, -55]);
  });

  test('a selection that changes during the step does not split it', () async {
    final rolled = await DiceExpression.create(
      '2d6',
      roller: PreRolledDiceRoller([1, 2]),
    ).roll();
    final selected = {0, 1};

    final stepped = await applyActions(
      rolled,
      (index, _) =>
          selected.contains(index) ? DieAction.reroll : DieAction.keep,
      roller: CallbackDiceRoller(
        rollCallback:
            ({
              required ndice,
              required nsides,
              required min,
              required dieType,
            }) async {
              selected.clear();
              return [6];
            },
        rollValsCallback: <T>(ndice, vals, {required dieType}) async => [],
      ),
    );

    expect(values(stepped.results), [6, 6]);
  });

  group('values that do not fit the dice are refused', () {
    Matcher refuses(Object value, [Object message = anything]) => throwsA(
      isA<RangeError>()
          .having((e) => e.invalidValue, 'invalidValue', value)
          .having((e) => e.message, 'message', message),
    );

    for (final (name, roller) in <(String, DiceRoller Function(List<int>))>[
      ('CallbackDiceRoller', (faces) => DiceTable(faces).roller),
      ('PreRolledDiceRoller', PreRolledDiceRoller.new),
      ('a roller of the app', AppRoller.new),
    ]) {
      Future<RollSummary> roll(String formula, List<int> faces) =>
          DiceExpression.create(formula, roller: roller(faces)).roll();

      test('a value that is not on the die, from $name', () async {
        await expectLater(roll('1d6', [7]), refuses(7));
        await expectLater(roll('1d6', [0]), refuses(0));
        await expectLater(roll('1D66', [6, 7]), refuses(7));
        await expectLater(roll('1dF', [2]), refuses(2));
        await expectLater(roll('1d[2,3,5,7]', [4]), refuses(4));
      });

      test('in a step, from $name', () async {
        final rolled = await DiceExpression.create(
          '2d6',
          roller: PreRolledDiceRoller([1, 2]),
        ).roll();

        for (final action in [DieAction.reroll, DieAction.rollAnother]) {
          await expectLater(
            applyActions(rolled, (_, _) => action, roller: roller([9])),
            refuses(9),
          );
        }
        await expectLater(reroll(rolled, roller: roller([9])), refuses(9));
      });
    }

    test('more or fewer values than dice', () async {
      Future<RollSummary> roll(String formula, List<int> faces) =>
          DiceExpression.create(formula, roller: AppRoller(faces)).roll();

      await expectLater(
        roll('3d6', [4, 5]),
        refuses(2, 'Expected 3 values for 3d6'),
      );
      await expectLater(
        roll('3d6', [4, 5, 6, 6]),
        refuses(4, 'Expected 3 values for 3d6'),
      );
      await expectLater(
        roll('1D66', [62]),
        refuses(1, 'Expected 2 values for 2d6'),
      );
      await expectLater(
        roll('2dF', [1]),
        refuses(1, 'Expected 2 values for 2dF'),
      );
      await expectLater(
        roll('1d[2,3]', []),
        refuses(0, 'Expected 1 values for 1d[2, 3]'),
      );
    });

    test('the error names the die', () async {
      Future<RollSummary> roll(String formula) =>
          DiceExpression.create(formula, roller: AppRoller([4])).roll();

      await expectLater(roll('1d3'), refuses(4, 'Not a face of a d3'));
      await expectLater(
        roll('1d[2,3,5,7]'),
        refuses(4, 'Not a face of a d[2, 3, 5, 7]'),
      );
    });

    test('no dice need no values', () async {
      final summary = await DiceExpression.create(
        '0d6',
        roller: AppRoller([]),
      ).roll();

      expect(summary.results, isEmpty);
    });
  });
}
