import 'package:mythic_dice_parser/mythic_dice_parser.dart';
import 'package:test/test.dart';

const DieAction keep = .keep;
const DieAction drop = .drop;
const DieAction again = .reroll;
const DieAction another = .rollAnother;

Future<RollSummary> roll(String formula, List<int> values) =>
    DiceExpression.create(formula, roller: PreRolledDiceRoller(values)).roll();

Future<RollSummary> act(
  RollSummary summary,
  DieActionChooser actionFor, [
  List<int> values = const [],
]) => applyActions(summary, actionFor, roller: PreRolledDiceRoller(values));

/// [chosen] for the dice at [indexes], [others] for the rest.
DieActionChooser at(
  Set<int> indexes,
  DieAction chosen, {
  DieAction others = keep,
}) =>
    (index, _) => indexes.contains(index) ? chosen : others;

List<int> values(Iterable<RolledDie> dice) => [for (final d in dice) d.result];

void main() {
  group('game systems', () {
    test('L5R 5e: keep some dice, roll another for each explosive', () async {
      const explosive = 6;
      List<int> unresolved(RollSummary summary) => [
        for (final (index, die) in summary.results.indexed)
          if (die.result == explosive && !die.exploded) index,
      ];
      final rolled = await roll('3d6', [explosive, 3, 5]);

      final kept = await act(rolled, at({0, 2}, keep, others: drop));
      expect(values(kept.results), [explosive, 5]);
      expect(unresolved(kept), [0]);

      final exploded = await act(kept, at({0}, another), [explosive]);
      expect(values(exploded.results), [explosive, explosive, 5]);
      expect(unresolved(exploded), [1], reason: 'the first die had its extra');

      final declined = await act(exploded, at({1}, drop));
      expect(values(declined.results), [explosive, 5]);
      expect(unresolved(declined), isEmpty);
    });

    test('L5R 4e and 7th Sea: keep any 3 of 5, plus 4', () async {
      final rolled = await roll('5d10+4 @keep=3', [9, 2, 7, 7, 3]);
      expect(rolled.detailedResults.tags, {'keep': '3'});

      final kept = await act(rolled, at({0, 2, 4}, keep, others: drop));

      expect(values(kept.results), [9, 7, 3, 4]);
      expect(kept.total, 23);
    });

    test('Cortex Prime: two chosen dice make the total', () async {
      final rolled = await roll('1d6+1d8+1d10', [5, 7, 4]);

      final total = await act(rolled, at({0, 1}, keep, others: drop));

      expect(total.total, 12);
      expect(total.discarded.single.nsides, 10);
    });

    test('Vampire 5e: Willpower re-rolls regular dice only', () async {
      final rolled = await roll('"Normal": 4d10#s>=6, "Hunger": 2d10#s>=6#f1', [
        2,
        7,
        3,
        4,
        1,
        8,
      ]);

      final rerolled = await act(
        rolled,
        (_, die) => die.groupLabel == 'Normal' && !die.success ? again : keep,
        [9, 2, 6],
      );

      expect(rerolled.groups?['Normal']?.successCount, 3);
      expect(rerolled.groups?['Hunger']?.results, [
        ...?rolled.groups?['Hunger']?.results,
      ]);
      expect(rerolled.successCount, 4);
    });

    test('Shadowrun: Second Chance re-rolls every die but the hits', () async {
      final rolled = await roll('5d6#s>=5', [5, 1, 6, 2, 3]);

      final rerolled = await act(
        rolled,
        (_, die) => die.success ? keep : again,
        [5, 4, 6],
      );

      expect(rerolled.successCount, 4);
    });

    test('Outgunned: re-roll the dice outside a matching set', () async {
      final rolled = await roll('5d6', [4, 4, 1, 2, 6]);
      bool matches(RolledDie die) =>
          rolled.results.where((d) => d.result == die.result).length > 1;

      final rerolled = await act(
        rolled,
        (_, die) => matches(die) ? keep : again,
        [4, 3, 3],
      );

      expect(values(rerolled.results), [4, 4, 4, 3, 3]);
    });

    test('Marvel Multiverse: an edge keeps the better of two dice', () async {
      final rolled = await roll('3d6', [2, 5, 3]);

      final both = await act(rolled, at({0}, another), [6]);
      final better = await act(both, at({0}, drop));

      expect(better.total, 14);
    });

    test('Ironsworn: burning momentum cancels a challenge die', () async {
      final rolled = await roll('"Action": 1d6+2, "Challenge": 2d10', [
        4,
        5,
        8,
      ]);

      final burned = await act(
        rolled,
        (_, die) =>
            die.groupLabel == 'Challenge' && die.result < 6 ? drop : keep,
      );

      expect(values(burned.groups!['Challenge']!.results), [8]);
      expect(burned.groups?['Action']?.total, 6);
    });

    test('Dogs in the Vineyard: spend two dice, keep the rest', () async {
      final rolled = await roll('5d6', [6, 1, 4, 3, 5]);

      final raised = await act(rolled, at({0, 4}, drop));

      expect(values(raised.results), [1, 4, 3]);
    });

    test('Year Zero: a choice after a push is not a push', () async {
      final rolled = await roll('5d6#s6 @push=1', [6, 2, 3, 1, 4]);
      final pushed = await reroll(
        rolled,
        roller: PreRolledDiceRoller([6, 2, 2, 5]),
      );

      final chosen = await act(pushed, at({4}, drop));

      expect((pushed.pushCount, chosen.pushCount), (1, 1));
      expect(chosen.pushLimit, 1);
      expect(chosen.successCount, 2);
      expect(
        [for (final die in chosen.results) die.locked],
        [true, false, false, false],
        reason: 'only the die the push kept is locked',
      );
    });
  });

  group('applyActions', () {
    test('tells equal dice apart by index', () async {
      final rolled = await roll('3d6', [1, 1, 5]);
      final picked = rolled.results.first;

      final byIndex = await act(rolled, at({0}, keep, others: again), [6, 6]);
      final byValue = await act(
        rolled,
        (_, die) => die == picked ? keep : again,
        [6],
      );

      expect(values(byIndex.results), [1, 6, 6]);
      expect(values(byValue.results), [1, 1, 6]);
    });

    test('takes the index in the results, not the order rolled', () async {
      final rolled = await roll('4d10#s>=6', [2, 7, 3, 4]);
      expect(values(rolled.results), [7, 2, 3, 4]);

      final dropped = await act(rolled, at({0}, drop));

      expect(values(dropped.results), [2, 3, 4]);
    });

    test('leaves the earlier summary as it was', () async {
      final rolled = await roll('3d6#s6', [6, 2, 3]);
      final before = rolled.toJson();

      await act(rolled, (index, _) => [another, again, drop][index], [6, 6]);

      expect(rolled.toJson(), before);
    });

    test('keeps constants without asking about them', () async {
      final asked = <int>[];
      Future<RollSummary> dropAll(RollSummary summary) =>
          act(summary, (index, _) {
            asked.add(index);
            return drop;
          });

      expect((await dropAll(await roll('2d6+4', [1, 2]))).total, 4);
      expect(asked, [0, 1]);
      asked.clear();
      expect((await dropAll(await roll('{2d6}', [1, 2]))).total, 3);
      expect(asked, isEmpty);
    });

    test('a new die has the group, scoring and lock rule of its die', () async {
      final rolled = await roll('"Base": 2d6#s>=5#f1 @lock=sf', [2, 3]);

      final acted = await act(rolled, (index, _) => [again, another][index], [
        1,
        5,
      ]);

      final [replacement, exploded, explosion] = acted.results.toList();
      expect((replacement.result, replacement.failure), (1, true));
      expect((exploded.result, exploded.exploded), (3, true));
      expect((explosion.result, explosion.success), (5, true));
      expect((explosion.explosion, explosion.exploded), (true, false));
      expect(acted.discarded.single.result, 2);
      for (final die in acted.results) {
        expect(die.groupLabel, 'Base');
        expect(die.scoreRules, rolled.results.first.scoreRules);
        expect(die.pushLock, PushLock.successesAndFailures);
      }
      expect(values(rerollableDice(acted)), [3]);
    });

    test('a new die for a subtracted die is subtracted', () async {
      final rolled = await roll('10 - 2d6#s6', [3, 4]);

      final acted = await act(
        rolled,
        (index, _) => index == 1 ? again : another,
        [6, 1],
      );

      expect(values(acted.results), [10, -6, -4, -1]);
      expect(
        [for (final die in acted.results) die.subtracted],
        [false, true, true, true],
      );
      expect(acted.total, -1);
      expect(acted.results[1].success, isTrue, reason: 'scored by its face');
    });

    test('names the operation the step performed', () async {
      final rolled = await roll('3d6', [1, 2, 3]);
      Future<(String, OpType)> node(List<DieAction> actions) async {
        final result = (await act(rolled, (index, _) => actions[index], [
          4,
          5,
          6,
        ])).detailedResults;
        expect(result.left, rolled.detailedResults);
        return (result.expression, result.opType);
      }

      expect(await node([drop, another, again]), (
        '(3d6) (choice)',
        OpType.reroll,
      ));
      expect(await node([drop, another, keep]), (
        '(3d6) (choice)',
        OpType.explode,
      ));
      expect(await node([drop, keep, keep]), ('(3d6) (choice)', OpType.drop));
    });

    test('the tags of the whole roll stay through steps and pushes', () async {
      final rolled = await roll('5d6#s6 @push=2 @keep=3', [6, 2, 3, 1, 4]);

      final chosen = await act(rolled, at({1}, drop));
      final pushed = await reroll(
        chosen,
        roller: PreRolledDiceRoller([1, 2, 3]),
      );
      final last = await act(pushed, at({1}, drop));

      for (final summary in [chosen, pushed, last]) {
        expect(summary.detailedResults.tags, {'push': '2', 'keep': '3'});
        expect(summary.pushLimit, 2);
      }
    });

    test('a group whose dice are all dropped keeps its label', () async {
      final rolled = await roll('"A": 1d6 @color=red, "B": 1d6', [2, 5]);

      final dropped = await act(rolled, at({0}, drop));

      expect(dropped.groups?['A']?.results, isEmpty);
      expect(dropped.groups?['A']?.tags, {'color': 'red'});
      expect(dropped.total, 5);
    });

    test('works on a summary rebuilt without its tree, then pushes', () async {
      final original = await roll('1D66 + 2d6#s6 @push=1', [4, 2, 6, 3]);
      final rebuilt = RollSummary(
        detailedResults: RollResult(
          expression: original.expression,
          opType: OpType.value,
          results: [
            for (final die in original.results)
              RolledDie.copyWith(
                RolledDie(
                  result: die.result,
                  dieType: die.dieType,
                  nsides: die.nsides,
                  success: die.success,
                ),
                scoreRules: die.scoreRules,
                from: const [],
              ),
          ],
          tags: const {'push': '1'},
        ),
      );

      final acted = await act(rebuilt, at({2}, another), [6]);
      final pushed = await reroll(
        acted,
        roller: PreRolledDiceRoller([5, 1, 2]),
      );

      expect(values(acted.results), [42, 6, 3, 6]);
      expect(values(pushed.results), [51, 6, 2, 6]);
      expect(pushed.successCount, 2);
      expect((pushed.pushCount, pushed.pushLimit), (1, 1));
    });
  });

  group('diceToRoll', () {
    test('lists the re-rolled and exploded dice in result order', () async {
      final rolled = await roll('4d10#s>=6+4', [2, 7, 3, 4]);

      expect(
        values(
          diceToRoll(rolled, (index, _) => [another, keep, again, drop][index]),
        ),
        [7, 3],
      );
      expect(diceToRoll(rolled, (_, _) => drop), isEmpty);
    });

    test('lists for a push what rerollableDice does', () async {
      final rolled = await roll('4d6#s6 @lock=s', [6, 2, 6, 3]);

      expect(
        rerollableDice(rolled),
        diceToRoll(rolled, (_, die) => die.success ? keep : again),
      );
    });
  });
}
