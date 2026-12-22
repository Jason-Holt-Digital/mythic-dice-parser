import 'dart:math';

import 'package:mythic_dice_parser/mythic_dice_parser.dart';
import 'package:test/test.dart';

import 'named_dice_test.dart'
    show
        DiceTable,
        damage,
        fate,
        keepOnly,
        positions,
        ring,
        shows,
        skill,
        symbolDie;

// Warhammer Fantasy Roleplay 3rd edition, from the list in
// https://rpggeek.com/thread/781746/random-dice-rolls
// http://brokentome.com/tools/DiceRoller.aspx has the same expertise die. A
// Righteous Success also counts as a success:
// https://www.orderofgamers.com/downloads/WFRP3_v2.pdf
final NamedDie expertise = symbolDie('expertise', [
  '',
  'success',
  'success righteous',
  'boon',
  'boon',
  'comet',
]);
final NamedDie challenge = symbolDie('challenge', [
  '',
  'challenge',
  'challenge',
  'challenge challenge',
  'challenge challenge',
  'chaos',
  'bane',
  'bane bane',
]);

/// Made up: two of three faces explode, for long chains.
final NamedDie wild = symbolDie('wild', ['', 'burst', 'burst burst']);

/// Made up: every face explodes.
final NamedDie sun = symbolDie('sun', ['light', 'light flare']);

DiceExpression create(String formula, {DiceRoller? roller}) =>
    DiceExpression.create(
      formula,
      roller: roller,
      dice: [expertise, challenge, wild, sun, ring, skill, damage, fate],
    );

Future<RollSummary> roll(String formula, List<int> faces) =>
    create(formula, roller: PreRolledDiceRoller(faces)).roll();

List<bool> exploded(RollSummary summary) => [
  for (final die in summary.results) die.exploded,
];

List<bool> explosion(RollSummary summary) => [
  for (final die in summary.results) die.explosion,
];

DieActionChooser rollAnotherOn(String symbol) =>
    (_, die) => shows(die, symbol) && !die.exploded
    ? DieAction.rollAnother
    : DieAction.keep;

void main() {
  group('Warhammer 3e: a Righteous Success rolls another die', () {
    const formula =
        '"Attack": 2dexpertise !"righteous", "Against": 1dchallenge';
    const faces = [3, 4, 3, 3, 6, 4];

    void expectOutcome(RollSummary rolled) {
      expect(positions(rolled.results), [3, 3, 3, 6, 4, 4]);
      expect(exploded(rolled), [true, true, true, false, false, false]);
      expect(explosion(rolled), [false, true, true, true, false, false]);
      expect(rolled.groups!['Attack']!.symbolCounts.unlock, {
        'success': 3,
        'righteous': 3,
        'comet': 1,
        'boon': 1,
      });
      expect(rolled.groups!['Against']!.symbolCounts.unlock, {'challenge': 2});
      expect(rolled.detailedResults.left!.opType, OpType.explode);
    }

    test('with the faces typed in up front', () async {
      expectOutcome(await roll(formula, faces));
    });

    test('with each die shown and asked for', () async {
      final table = DiceTable(faces);

      expectOutcome(await create(formula, roller: table.roller).roll());

      const expertiseFaces = '|success|success+righteous|boon|boon|comet';
      expect(table.requests.take(4), [
        '2dexpertise $expertiseFaces',
        '1dexpertise $expertiseFaces',
        '1dexpertise $expertiseFaces',
        '1dexpertise $expertiseFaces',
      ]);
      expect(table.requests.last, startsWith('1dchallenge '));
      expect(table.requests, hasLength(5));
    });

    test('and not again in a choice or a push afterwards', () async {
      final rolled = await roll(formula, faces);
      expect(diceToRoll(rolled, rollAnotherOn('righteous')), isEmpty);

      final chosen = await applyActions(rolled, keepOnly({0, 3, 4, 5}));
      expect(positions(chosen.results), [3, 6, 4, 4]);

      final pushed = await reroll(
        chosen,
        lockWhere: (die) => shows(die, 'comet'),
        roller: PreRolledDiceRoller([3, 3, 1]),
      );
      expect(positions(pushed.results), [3, 6, 3, 1]);
      expect(exploded(pushed), everyElement(isFalse));
      expect(pushed.groups!['Attack']!.symbolCounts.unlock, {
        'success': 2,
        'righteous': 2,
        'comet': 1,
      });
    });
  });

  group('only a die that shows the symbol explodes', () {
    test('in a mixed pool, one chain at a time', () async {
      final table = DiceTable([6, 1, 12, 3, 4, 6, 2, 11, 1]);
      final rolled = await create(
        '(2dring + 2dskill + 1d6) !"explosive"',
        roller: table.roller,
      ).roll();

      expect(
        [for (final request in table.requests) request.split(' ').first],
        ['2dring', '2dskill', '1d6', '1dring', '1dring', '1dskill', '1dskill'],
      );
      expect(positions(rolled.results), [6, 6, 2, 12, 11, 1, 1, 3, null]);
      expect(rolled.total, 4);
    });

    test('and once, however often it shows the symbol', () async {
      final rolled = await roll('2ddamage !"effect"', [6, 1, 5, 3]);

      expect(positions(rolled.results), [6, 5, 3, 1]);
      expect(exploded(rolled), [true, true, false, false]);
    });

    test('and one extra die at most, also with a second operator', () async {
      final rolled = await roll('1dsun !o"light" !o"flare"', [2, 1]);
      expect(positions(rolled.results), [2, 1]);

      final continued = await roll('1dwild !o"burst" !"burst"', [2, 3, 1]);
      expect(positions(continued.results), [3, 1, 2]);
      expect(exploded(continued), [true, false, true]);
    });
  });

  test('the once form adds one die that does not explode', () async {
    for (final formula in ['1dsun !o"light"', '1dsun!O"light"']) {
      final rolled = await roll(formula, [2, 2]);

      expect(positions(rolled.results), [2, 2], reason: formula);
      expect(exploded(rolled), [true, false], reason: formula);
      expect(explosion(rolled), [false, true], reason: formula);
    }
  });

  test(
    'extra dice keep the group, score rules and lock of their die',
    () async {
      final rolled = await roll(
        '("A": 1ddamage#s>=1 @lock=none, "B": 1dring) !"effect"',
        [5, 1, 6, 1],
      );

      expect(positions(rolled.groups!['A']!.results), [5, 6, 1]);
      expect(rolled.groups!['A']!.successCount, 3);
      expect(rerollableDice(rolled), hasLength(4));
    },
  );

  test('works between the other operators', () async {
    const faces = [3, 1, 2, 5, 6, 4, 1];
    final rolled = await roll('4ddamage ro<1 !"effect" kh2 + 1', faces);

    expect(positions(rolled.results.take(2)), [6, 2]);
    expect(rolled.total, 6);
  });

  group('gives the dice of rolling another by hand', () {
    for (final (formula, symbol, dice) in [
      ('3dexpertise', 'righteous', [expertise, expertise, expertise]),
      ('(2dring + 2dskill)', 'explosive', [ring, ring, skill, skill]),
      (
        '("A": 2dwild, "B": 1dring + 1dwild)',
        'burst',
        [wild, wild, ring, wild],
      ),
      ('(3ddamage#s>=0 @lock=none)', 'effect', [damage, damage, damage]),
    ]) {
      // The formula finishes the chain of one die before the next die. By
      // hand, every die of a round is rolled before the next round. So each
      // die has its own list of faces, handed out in both orders.
      test('$formula !"$symbol"', () async {
        for (var seed = 0; seed < 300; seed++) {
          final random = Random(seed);
          final chains = [
            for (final die in dice)
              [
                for (
                  int? face = random.nextInt(die.faces.length) + 1;
                  face != null;
                  face = die.faceAt(face).symbols.contains(symbol)
                      ? random.nextInt(die.faces.length) + 1
                      : null
                )
                  face,
              ],
          ];
          List<int> round(int number) => [
            for (final chain in chains)
              if (number < chain.length) chain[number],
          ];

          final automatic = await roll('$formula !"$symbol"', [
            ...round(0),
            for (final chain in chains) ...chain.skip(1),
          ]);

          var byHand = await roll(formula, round(0));
          for (var number = 1; round(number).isNotEmpty; number++) {
            byHand = await applyActions(
              byHand,
              rollAnotherOn(symbol),
              roller: PreRolledDiceRoller(round(number)),
            );
          }

          expect(diceToRoll(byHand, rollAnotherOn(symbol)), isEmpty);
          expect(
            automatic.results,
            unorderedEquals(byHand.results),
            reason: 'seed $seed',
          );
        }
      });
    }
  });

  test('a symbol is any text without a double quote', () async {
    final ids = ['light side', 'wild-card', 'Omen', 'omen', 'o', '>=5', 'é'];
    final odd = NamedDie('odd', [
      DieFace(),
      for (final id in ids) DieFace(symbols: [id]),
    ]);

    for (final (index, id) in ids.indexed) {
      for (final operator in ['!', '!o']) {
        final rolled = await DiceExpression.create(
          '${ids.length}dodd$operator"$id"',
          roller: PreRolledDiceRoller([
            for (var face = 0; face < ids.length; face++) face + 2,
            1,
          ]),
          dice: [odd],
        ).roll();

        expect(rolled.results, hasLength(ids.length + 1));
        expect(
          rolled.results.where((die) => die.exploded).single.position,
          index + 2,
          reason: '$operator"$id"',
        );
      }
    }
  });

  group('is refused in create', () {
    void expectRefused(String formula, String message) => expect(
      () => create(formula),
      throwsA(
        isA<FormatException>().having((e) => e.message, 'message', message),
      ),
      reason: formula,
    );

    test('when no die before it can show the symbol', () {
      for (final (formula, operator) in [
        ('2dexpertise !"rightous"', '!"rightous"'),
        ('2dexpertise !"Righteous"', '!"Righteous"'),
        ('2dexpertise !O"rightous"', '!o"rightous"'),
        ('2dexpertise !""', '!""'),
        ('1dring + 2dexpertise !"explosive"', '!"explosive"'),
        ('4d6 !"righteous"', '!"righteous"'),
        ('4dfate !"righteous"', '!"righteous"'),
        ('(2dexpertise#) !"righteous"', '!"righteous"'),
        ('!"righteous"', '!"righteous"'),
      ]) {
        expectRefused(
          formula,
          "'$operator' needs a die that can show that symbol",
        );
      }
    });

    test('when it would never end', () {
      expectRefused(
        '(1dring + 1dsun) !"light"',
        "'!\"light\"' would never end, because every face of the die 'sun' "
            'shows that symbol',
      );
      expect(() => create('1dsun !"flare"'), returnsNormally);
    });

    test('but not for a die the formula rolls none of', () async {
      final rolled = await roll('(0dsun + 1dwild) !"burst"', [2, 1]);
      expect(positions(rolled.results), [2, 1]);

      for (final formula in ['0dsun !"light"', '(0dsun + 2dring) !"light"']) {
        final none = await roll(formula, [1, 1]);
        expect(exploded(none), everyElement(isFalse), reason: formula);
      }
      expectRefused(
        '(0dsun + 1dsun) !"light"',
        "'!\"light\"' would never end, because every face of the die 'sun' "
            'shows that symbol',
      );
    });

    test('with a target, or as another operator', () {
      for (final formula in [
        '2dexpertise !"righteous" 2',
        '2dexpertise !"righteous" !!',
        '2dexpertise !"righteous',
        '2dexpertise !="righteous"',
        '2dexpertise !!"righteous"',
        '2dexpertise r"righteous"',
      ]) {
        expectRefused(formula, 'Error parsing dice expression');
      }
    });
  });

  test('a label with an exclamation mark stays a label', () async {
    final rolled = await roll('"Boom!": 1d6!, "o!": 1d6!o', [6, 2, 6, 6]);

    expect(rolled.groups!['Boom!']!.total, 8);
    expect(rolled.groups!['o!']!.total, 12);
  });
}
