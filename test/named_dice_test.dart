import 'dart:convert';
import 'dart:math';

import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:mythic_dice_parser/mythic_dice_parser.dart';
import 'package:test/test.dart';

/// A die with symbols only. Each string lists the symbols of one face.
NamedDie symbolDie(String name, List<String> faces) => NamedDie(name, [
  for (final face in faces)
    DieFace(symbols: face.split(' ').where((symbol) => symbol.isNotEmpty)),
]);

// Genesys and Star Wars, from the tables `green`, `yellow` and `purple` in
// https://github.com/SkyJedi/FFGNDS-Discord-Dice-Roller/blob/HEAD/modules/SW.GENESYS/dice.js
final NamedDie ability = symbolDie('ability', [
  '',
  'success',
  'success',
  'success success',
  'advantage',
  'advantage',
  'success advantage',
  'advantage advantage',
]);
final NamedDie proficiency = symbolDie('proficiency', [
  '',
  'success',
  'success',
  'success success',
  'success success',
  'advantage',
  'success advantage',
  'success advantage',
  'success advantage',
  'advantage advantage',
  'advantage advantage',
  'triumph',
]);
final NamedDie difficulty = symbolDie('difficulty', [
  '',
  'failure',
  'failure failure',
  'threat',
  'threat',
  'threat',
  'threat threat',
  'failure threat',
]);

// Three skulls, two white shields and one black shield, from
// https://dice.onl/games/heroquest
final NamedDie combat = symbolDie('combat', [
  'skull',
  'skull',
  'skull',
  'white',
  'white',
  'black',
]);

// Legend of the Five Rings 5th edition, from
// https://gitlab.com/teaml5r/l5r5e/-/blob/master/system/scripts/dice/dietype/ring-die.js
// and ability-die.js next to it.
final NamedDie ring = symbolDie('ring', [
  '',
  'opportunity strife',
  'opportunity',
  'success strife',
  'success',
  'explosive strife',
]);
final NamedDie skill = symbolDie('skill', [
  '',
  '',
  'opportunity',
  'opportunity',
  'opportunity',
  'success strife',
  'success strife',
  'success',
  'success',
  'success opportunity',
  'explosive strife',
  'explosive',
]);

/// Made up: a damage die with a number on every face and an effect on some.
final NamedDie damage = NamedDie('damage', [
  DieFace(number: 1),
  DieFace(number: 2),
  DieFace(number: 0),
  DieFace(number: 0),
  DieFace(number: 1, symbols: const ['effect']),
  DieFace(number: 3, symbols: const ['effect', 'effect']),
]);

final NamedDie fate = NamedDie.numbers('fate', const [-1, -1, 0, 0, 1, 1]);

final List<NamedDie> allDice = [
  ability,
  proficiency,
  difficulty,
  combat,
  ring,
  skill,
  damage,
  fate,
];

DiceExpression create(String formula, {DiceRoller? roller}) =>
    DiceExpression.create(formula, roller: roller, dice: allDice);

Future<RollSummary> roll(String formula, List<int> positions) =>
    create(formula, roller: PreRolledDiceRoller(positions)).roll();

List<int> values(Iterable<RolledDie> dice) => [for (final d in dice) d.result];

List<int?> positions(Iterable<RolledDie> dice) => [
  for (final die in dice) die.position,
];

/// The symbols each die shows, such as `success strife`.
List<String> shown(Iterable<RolledDie> dice) => [
  for (final die in dice) die.face!.symbols.join(' '),
];

bool shows(RolledDie die, String symbol) =>
    die.face?.symbols.contains(symbol) ?? false;

DieAction explode(int index, RolledDie die) =>
    shows(die, 'explosive') && !die.exploded
    ? DieAction.rollAnother
    : DieAction.keep;

DieActionChooser keepOnly(Set<int> indexes) =>
    (index, _) => indexes.contains(index) ? DieAction.keep : DieAction.drop;

/// A roller an app wrote before named dice existed. It gives [faces] to every
/// request, whatever the die.
class OldAppRoller extends DiceRoller {
  new(this.faces);

  final List<int> faces;

  final requests = <String>[];

  @override
  Stream<int> roll({
    required int ndice,
    required int nsides,
    int min = 1,
    DieType dieType = DieType.polyhedral,
  }) {
    requests.add('${ndice}d$nsides');
    return Stream.fromIterable(faces);
  }

  @override
  Stream<T> rollVals<T>(
    int ndice,
    List<T> vals, {
    DieType dieType = DieType.polyhedral,
  }) => throw UnsupportedError('not asked for named dice');
}

/// A player at a table who is shown the die to roll.
class DiceTable {
  new(Iterable<int> positions) : _positions = [...positions];

  final List<int> _positions;

  final requests = <String>[];

  late final roller = CallbackDiceRoller(
    rollCallback: ({
      required ndice,
      required nsides,
      required min,
      required dieType,
    }) async => _take(ndice, 'd$nsides'),
    rollValsCallback: <T>(ndice, vals, {required dieType}) async =>
        throw UnsupportedError('not asked for named dice'),
    rollFacesCallback: (ndice, die) async {
      final faces = die.faces.map((face) => face.symbols.join('+')).join('|');
      return _take(ndice, 'd${die.name} $faces');
    },
  );

  List<int> _take(int ndice, String die) {
    requests.add('$ndice$die');
    final taken = _positions.sublist(0, ndice);
    _positions.removeRange(0, ndice);
    return taken;
  }
}

void main() {
  group('game systems', () {
    test('Genesys: each pool reports the symbols its dice show', () async {
      final rolled = await roll(
        '"Skill": 2dability + 1dproficiency, "Against": 2ddifficulty',
        [4, 7, 12, 3, 1],
      );

      expect(shown(rolled.results), [
        'success success',
        'success advantage',
        'triumph',
        'failure failure',
        '',
      ]);
      expect(rolled.symbolCounts.unlock, {
        'success': 3,
        'advantage': 1,
        'triumph': 1,
        'failure': 2,
      }, reason: 'failure does not cancel success');
      expect(rolled.groups!['Skill']!.symbolCounts.unlock, {
        'success': 3,
        'advantage': 1,
        'triumph': 1,
      });
      expect(rolled.groups!['Against']!.symbolCounts.unlock, {'failure': 2});
      expect(rolled.successCount, 0, reason: 'the formula scores nothing');
    });

    test('Genesys: dice of different kinds on the same face differ', () async {
      final rolled = await roll('1dability + 1ddifficulty', [1, 1]);

      expect(rolled.results[0].face, rolled.results[1].face);
      expect(rolled.results[0], isNot(rolled.results[1]));
    });

    test('HeroQuest: white and black shields stay apart', () async {
      final rolled = await roll('4dcombat', [1, 4, 6, 5]);

      expect(rolled.symbolCounts.unlock, {'skull': 1, 'white': 2, 'black': 1});
      expect(values(rolled.results), [0, 0, 0, 0]);
      expect(rolled.results[1], isNot(rolled.results[2]));
    });

    test('L5R 5e: choose dice, then roll another per explosive', () async {
      final rolled = await roll('3dring + 2dskill', [6, 2, 5, 12, 1]);

      final kept = await applyActions(rolled, keepOnly({0, 3}));
      expect(shown(kept.results), ['explosive strife', 'explosive']);
      expect(kept.symbolCounts.unlock, {'explosive': 2, 'strife': 1});

      expect(diceToRoll(kept, explode).map((die) => die.namedDie), [
        ring,
        skill,
      ]);
      final exploded = await applyActions(
        kept,
        explode,
        roller: PreRolledDiceRoller([5, 11]),
      );
      expect(shown(exploded.results), [
        'explosive strife',
        'success',
        'explosive',
        'explosive strife',
      ]);
      expect(exploded.results[1].namedDie, ring);
      expect(exploded.results[3].namedDie, skill);

      final again = await applyActions(
        exploded,
        explode,
        roller: PreRolledDiceRoller([9]),
      );
      expect(again.symbolCounts.unlock, {
        'explosive': 3,
        'strife': 2,
        'success': 2,
      });
      expect(diceToRoll(again, explode), isEmpty);
    });

    test('a die with numbers and symbols: total and effects', () async {
      final rolled = await roll('4ddamage + 2', [5, 6, 2, 3]);
      expect(rolled.total, 8);
      expect(rolled.symbolCounts.unlock, {'effect': 3});

      final best = await roll('4ddamage kh2', [5, 6, 2, 3]);
      expect(values(best.results), [3, 2]);
      expect(best.symbolCounts.unlock, {'effect': 2});
      expect(best.discarded.symbolCounts.unlock, {'effect': 1});
    });

    test(
      'Fate: a die with only numbers does what an inline one does',
      () async {
        for (final operators in ['', ' + 2', ' kh2', '!', ' - 1d6', ' #s>=1']) {
          Future<RollSummary> seeded(String formula) => DiceExpression.create(
            formula,
            roller: RNGRoller(Random(7)),
            dice: [fate],
          ).roll();

          final named = await seeded('4dfate$operators');
          final inline = await seeded('4d[-1,-1,0,0,1,1]$operators');

          expect(values(named.results), values(inline.results));
          expect(values(named.discarded), values(inline.discarded));
          expect(named.successCount, inline.successCount);
          expect(named.symbolCounts, isEmpty);
        }
      },
    );
  });

  group('dice from outside', () {
    const formula = '"Ring": 3dring, "Skill": 2dskill + 1d6';

    /// Rolls [formula], keeps four dice, rolls another for each explosive and
    /// pushes the dice without a success.
    Future<RollSummary> play(DiceRoller Function(List<int>) rollerFor) async {
      final rolled = await create(
        formula,
        roller: rollerFor([6, 2, 5, 12, 1, 4]),
      ).roll();
      final chosen = await applyActions(rolled, keepOnly({0, 2, 3, 5}));
      final exploded = await applyActions(
        chosen,
        explode,
        roller: rollerFor([1, 8]),
      );
      return await reroll(
        exploded,
        lockWhere: (die) => shows(die, 'success') || shows(die, 'explosive'),
        roller: rollerFor([4, 6]),
      );
    }

    void expectOutcome(RollSummary pushed) {
      expect(positions(pushed.results), [6, 4, 5, 12, 8, null]);
      expect(pushed.results.last.result, 6);
      expect(
        [for (final die in pushed.results) die.locked],
        [true, false, true, true, true, false],
      );
      expect(pushed.groups!['Ring']!.symbolCounts.unlock, {
        'explosive': 1,
        'strife': 2,
        'success': 2,
      });
      expect(pushed.groups!['Skill']!.symbolCounts.unlock, {
        'explosive': 1,
        'success': 1,
      });
      expect(pushed.pushCount, 1);
    }

    test('typed in before each step', () async {
      expectOutcome(await play(PreRolledDiceRoller.new));
    });

    test('asked for on demand, with the die shown', () async {
      final table = DiceTable([6, 2, 5, 12, 1, 4, 1, 8, 4, 6]);

      expectOutcome(await play((_) => table.roller));

      const ringFaces =
          '|opportunity+strife|opportunity|success+strife|success'
          '|explosive+strife';
      expect(table.requests.first, '3dring $ringFaces');
      expect(
        [for (final request in table.requests) request.split(' ').first],
        ['3dring', '2dskill', '1d6', '1dring', '1dskill', '1dring', '1d6'],
      );
    });

    test('asked for on demand by an app without rollFacesCallback', () async {
      final requests = <int>[];
      final rolled = await create(
        '2dring',
        roller: CallbackDiceRoller(
          rollCallback:
              ({
                required ndice,
                required nsides,
                required min,
                required dieType,
              }) async {
                requests.add(nsides);
                return [6, 1];
              },
          rollValsCallback: <T>(ndice, vals, {required dieType}) async => [],
        ),
      ).roll();

      expect(requests, [6]);
      expect(shown(rolled.results), ['explosive strife', '']);
    });

    test('from a roller that knows nothing about named dice', () async {
      final skillRoller = OldAppRoller([6]);
      final rolled = await create('1dring', roller: skillRoller).roll();
      final exploded = await applyActions(
        rolled,
        explode,
        roller: skillRoller..faces[0] = 2,
      );
      final chosen = await applyActions(exploded, keepOnly({1}));
      final pushed = await reroll(chosen, roller: skillRoller..faces[0] = 5);

      expect(skillRoller.requests, ['1d6', '1d6', '1d6']);
      expect(shown(exploded.results), [
        'explosive strife',
        'opportunity strife',
      ]);
      expect(pushed.symbolCounts.unlock, {'success': 1});
    });

    test(
      'a position the die does not have, or a wrong number of them',
      () async {
        Matcher refuses(Object value, [Object message = anything]) => throwsA(
          isA<RangeError>()
              .having((e) => e.invalidValue, 'invalidValue', value)
              .having((e) => e.message, 'message', message),
        );
        CallbackDiceRoller callback(List<int> faces) => CallbackDiceRoller(
          rollCallback: ({
            required ndice,
            required nsides,
            required min,
            required dieType,
          }) async => [],
          rollValsCallback: <T>(ndice, vals, {required dieType}) async => [],
          rollFacesCallback: (ndice, die) async => faces,
        );
        final rolled = await roll('2dring', [1, 2]);

        for (final rollerFor in [
          PreRolledDiceRoller.new,
          OldAppRoller.new,
          callback,
        ]) {
          for (final wrong in [0, 7]) {
            final roller = rollerFor([wrong]);
            await expectLater(
              create('1dring', roller: roller).roll(),
              refuses(wrong),
            );
            for (final action in [DieAction.reroll, DieAction.rollAnother]) {
              await expectLater(
                applyActions(
                  rolled,
                  (_, _) => action,
                  roller: rollerFor([wrong]),
                ),
                refuses(wrong),
              );
            }
            await expectLater(
              reroll(rolled, roller: rollerFor([wrong])),
              refuses(wrong),
            );
          }
        }
        for (final rollerFor in [OldAppRoller.new, callback]) {
          await expectLater(
            create('1dring', roller: rollerFor([7])).roll(),
            refuses(7, 'Not a face of a dring'),
          );
          for (final wrong in [
            [1],
            [1, 2, 3],
          ]) {
            await expectLater(
              create('2dring', roller: rollerFor(wrong)).roll(),
              refuses(wrong.length, 'Expected 2 values for 2dring'),
            );
          }
        }
        await expectLater(
          create('2dring', roller: PreRolledDiceRoller([1])).roll(),
          throwsA(isA<PreRolledDiceRollerExhaustedException>()),
        );
      },
    );
  });

  group('symbol counts', () {
    IMap<String, int> add(IMap<String, int> a, IMap<String, int> b) => {
      for (final symbol in {...a.keys, ...b.keys})
        symbol: (a[symbol] ?? 0) + (b[symbol] ?? 0),
    }.lock;

    test('of a roll are the sum of those of its groups', () async {
      for (var seed = 0; seed < 50; seed++) {
        final rolled = await create(
          '"A": 3dability + 2dproficiency, "B": 4ddifficulty, '
          '"C": 3ddamage kh2',
          roller: RNGRoller(Random(seed)),
        ).roll();

        expect(
          rolled.groups!.values.map((group) => group.symbolCounts).reduce(add),
          rolled.symbolCounts,
        );
      }
    });

    test('lose exactly the symbols of a dropped die', () async {
      for (var seed = 0; seed < 20; seed++) {
        final rolled = await create(
          '3dproficiency + 2dring + 2ddamage',
          roller: RNGRoller(Random(seed)),
        ).roll();

        for (final (index, die) in rolled.results.indexed) {
          final dropped = await applyActions(
            rolled,
            (i, _) => i == index ? DieAction.drop : DieAction.keep,
          );
          expect(
            add(dropped.symbolCounts, [die].lock.symbolCounts),
            rolled.symbolCounts,
          );
        }
      }
    });

    test('do not depend on the order of the dice', () async {
      final random = Random(3);
      for (var i = 0; i < 20; i++) {
        final landed = [
          for (var die = 0; die < 6; die++) random.nextInt(12) + 1,
        ];

        expect(
          (await roll('6dskill', landed)).symbolCounts,
          (await roll('6dskill', landed.reversed.toList())).symbolCounts,
        );
      }
    });
  });

  group('a face', () {
    test('that shows 0 differs from one without a number', () async {
      final die = NamedDie('eye', [DieFace(number: 0), DieFace()]);
      final [zero, blank] = (await DiceExpression.create(
        '2deye',
        roller: PreRolledDiceRoller([1, 2]),
        dice: [die],
      ).roll()).results.toList();

      expect((zero.result, blank.result), (0, 0));
      expect((zero.face!.number, blank.face!.number), (0, null));
    });

    test('follows a die that is re-rolled in the formula', () async {
      final rolled = await roll('2ddamage ro<1', [3, 5, 6]);

      expect(positions(rolled.results), [6, 5]);
      expect(values(rolled.results), [3, 1]);
      expect(rolled.symbolCounts.unlock, {'effect': 3});
    });

    test('is not changed by a clamp', () async {
      final rolled = await roll('1ddamage c>2', [6]);

      expect(rolled.results.single.result, 2);
      expect(rolled.results.single.face!.number, 3);
      expect(rolled.symbolCounts.unlock, {'effect': 2});
    });

    test('is what a rolled die prints', () async {
      final rolled = await roll('1ddamage + 1dring + 1dring', [5, 6, 1]);

      expect(rolled.results.map((die) => '$die'), [
        '1 effect(ddamage)',
        'explosive strife(dring)',
        '(dring)',
      ]);
    });
  });

  group('operators', () {
    Matcher refuses(String message) => throwsA(
      isA<FormatException>().having((e) => e.message, 'message', message),
    );

    test('that need numbers refuse a die with a face without one', () {
      for (final (formula, operator) in [
        ('2dring kh', 'kh'),
        ('2dring-L', '-l'),
        ('2dring ->1', '->'),
        ('2dring s', 's'),
        ('2dring c>1', 'c>'),
        ('2dring r1', 'r'),
        ('2dring!', '!'),
        ('2dring!!', '!!'),
        ('2dring#>1', '#>'),
        ('2dring#>', '#>'),
        ('2dring#s', '#s'),
        ('(2dring + 1d6)#s>=5', '#s>='),
        ('2dring - 1', '-'),
        ('1d6 - 1dring', '-'),
        ('-1dring', '-'),
        ('2dring * 2', '*'),
        ('{2dring}', '{}'),
        ('(1dring)d6', 'd'),
        ('1d(1dring)', 'd'),
        ('(1dring)d%', 'd'),
        ('4d6kh(1dring)', 'kh'),
        ('("A": 2dring, "B": 1d6)kh', 'kh'),
      ]) {
        expect(
          () => create(formula),
          refuses(
            "'$operator' needs a number on every face, "
            "and the die 'ring' has a face without one",
          ),
          reason: formula,
        );
      }
    });

    test('that need a target are refused without one', () {
      for (final (formula, operator) in [
        ('2ddamage#>', '#>'),
        ('2ddamage#s>=', '#s>='),
        ('2ddamage r', 'r'),
        ('2ddamage ro<', 'ro<'),
        ('2ddamage c>', 'c>'),
        ('2ddamage ->', '->'),
        ('(1d6 + 1dfate) -=', '-='),
      ]) {
        expect(
          () => create(formula),
          refuses("'$operator' needs a number after it"),
          reason: formula,
        );
      }
      for (final formula in [
        '2ddamage#',
        '2ddamage#s',
        '2ddamage kh',
        '1d6#>',
      ]) {
        expect(() => create(formula), returnsNormally, reason: formula);
      }
    });

    test('that subtract dice or make them one number refuse symbols', () {
      for (final (formula, operator) in [
        ('10 - 2ddamage', '-'),
        ('2ddamage * 2', '*'),
        ('2ddamage!!', '!!'),
        ('{2ddamage}', '{}'),
        ('(1ddamage)d6', 'd'),
      ]) {
        expect(
          () => create(formula),
          refuses(
            "'$operator' works with numbers only, "
            "and the die 'damage' has symbols",
          ),
          reason: formula,
        );
      }
    });

    test('a comma needs a label on dice with symbols', () {
      for (final formula in [
        '2dring, 1d6',
        '1d6, 2dring',
        '"A": 1d6, 2dring',
        '"A": (2dring, 1d6)',
      ]) {
        expect(
          () => create(formula),
          refuses(
            'A comma adds up dice without a label, which would lose the faces '
            "of the die 'ring'. Add a label, or use + for one pool",
          ),
          reason: formula,
        );
      }
      expect(() => create('2ddamage, 1d6'), throwsFormatException);
    });

    test('that the faces allow still work', () async {
      expect((await roll('3dring#', [6, 1, 4])).total, 3);
      expect((await roll('3ddamage#>=1', [5, 6, 3])).total, 2);
      expect((await roll('2ddamage#s>=1 - 1', [5, 3])).successCount, 1);
      expect((await roll('1ddamage!', [6, 1])).total, 4);
      expect((await roll('2dfate, 1d6', [1, 2, 3])).total, 1);
      expect((await roll('{2dfate} - 1dfate * 2', [5, 5, 1])).total, 4);
      expect((await roll('2dring + 1d6 + 2', [1, 1, 3])).total, 5);
      expect(
        (await roll('"A": 0dring, "B": 1dring', [5])).symbolCounts.unlock,
        {'success': 1},
      );
      expect(
        (await roll('("A": 1dring @x=1, "B": 1d6-1) @push=1', [
          5,
          3,
        ])).groups!['A']!.symbolCounts.unlock,
        {'success': 1},
      );
    });
  });

  group('names', () {
    test('a formula cannot spell are refused by the die', () {
      for (final name in ['', 'Ring', 'ring2', 'my die', 'é', 'f', 'd', 'dd']) {
        expect(
          () => NamedDie.numbers(name, const [1, 2]),
          throwsArgumentError,
          reason: name,
        );
      }
    });

    test('must differ within one call', () {
      expect(
        () => DiceExpression.create('1dfate', dice: [fate, ring, fate]),
        throwsArgumentError,
      );
    });

    test('that no die has are named in the error', () {
      for (final (formula, name, offset) in [
        ('2d6 + 1drign', 'rign', 8),
        ('4dfatekh', 'fatekh', 2),
        ('2ddifficult', 'difficult', 2),
        ('4df', 'f', 2),
      ]) {
        expect(
          () => create(formula),
          throwsA(
            isA<FormatException>()
                .having((e) => e.message, 'message', "No die is named '$name'")
                .having((e) => e.offset, 'offset', offset),
          ),
        );
      }
    });

    test('may start with the name of another die', () async {
      final dice = [
        NamedDie.numbers('ring', const [1, 2]),
        NamedDie.numbers('ringtwo', const [10, 20]),
      ];
      Future<int> total(String formula) async => (await DiceExpression.create(
        formula,
        roller: PreRolledDiceRoller([1, 2]),
        dice: dice,
      ).roll()).total;

      expect(await total('1dring + 1dringtwo'), 21);
      expect(await total('1dringtwo + 1dring'), 12);
    });

    test('can mean different dice in two calls', () async {
      Future<int> total(List<int> numbers) async =>
          (await DiceExpression.create(
            '1dfate',
            roller: PreRolledDiceRoller([1]),
            dice: [NamedDie.numbers('fate', numbers)],
          ).roll()).total;

      expect(
        [
          await total([5, 6]),
          await total([7, 8]),
        ],
        [5, 7],
      );
    });

    test('of only ds leave a die for the number of sides alone', () async {
      final rolled = await roll('2dd%', [4, 1, 3]);

      expect(values(rolled.results), [1, 3]);
      expect(rolled.results.first.nsides, 4);
    });
  });

  test('a die needs two faces', () {
    expect(() => NamedDie.numbers('one', const [1]), throwsArgumentError);
  });

  test('dice are equal when their definition and position are', () {
    RolledDie landed(NamedDie die, [int position = 1]) =>
        RolledDie.named(die: die, position: position);
    NamedDie oneSymbol(String name, String symbol) =>
        symbolDie(name, [symbol, '']);

    expect(landed(oneSymbol('a', 'x')), landed(oneSymbol('a', 'x')));
    expect(landed(oneSymbol('a', 'x')), isNot(landed(oneSymbol('b', 'x'))));
    expect(landed(oneSymbol('a', 'x')), isNot(landed(oneSymbol('a', 'y'))));
    expect(landed(oneSymbol('a', 'x')), isNot(landed(oneSymbol('a', 'x'), 2)));
    expect(
      DieFace(symbols: const ['x']),
      isNot(DieFace(symbols: const ['x', 'x'])),
    );
    expect(DieFace(number: 0), isNot(DieFace()));
  });

  group('saved rolls', () {
    /// Rebuilds a die from its JSON alone, with what `toJson()` leaves out
    /// taken from [scored], as an app does that saves those itself.
    RolledDie rebuiltDie(Map<String, dynamic> json, RolledDie scored) {
      final die = switch (json) {
        {
          'namedDie': final Map<String, dynamic> die,
          'position': final int position,
        } =>
          RolledDie.named(die: NamedDie.fromJson(die), position: position),
        _ => RolledDie(
          result: json['result'] as int? ?? 0,
          dieType: DieType.values.byName(json['dieType'] as String),
          nsides: json['nsides'] as int? ?? 0,
          potentialValues:
              (json['potentialValues'] as List<dynamic>? ?? const [])
                  .cast<int>(),
        ),
      };
      return RolledDie.copyWith(
        die,
        result: json['result'] as int? ?? 0,
        success: json['success'] as bool?,
        exploded: json['exploded'] as bool?,
        explosion: json['explosion'] as bool?,
        locked: json['locked'] as bool?,
        discarded: json['discarded'] as bool?,
        groupLabel: json['groupLabel'] as String?,
        scoreRules: scored.scoreRules,
        from: const [],
      );
    }

    RollSummary rebuilt(RollSummary original) {
      final json =
          jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>;
      List<RolledDie> dice(String key, IList<RolledDie> scored) => [
        for (final (index, die)
            in (json[key] as List<dynamic>? ?? const []).indexed)
          rebuiltDie(die as Map<String, dynamic>, scored[index]),
      ];
      return RollSummary(
        detailedResults: RollResult(
          expression: json['expression'] as String,
          opType: OpType.value,
          results: dice('results', original.results),
          discarded: dice('discarded', original.discarded),
        ),
      );
    }

    test('rebuild, step and push without the definitions of the app', () async {
      final original = await roll(
        '"Pool": 2dring + 1ddamage#s>=3 + 2d6 kh1, "Fate": 1dfate + 3',
        [6, 1, 6, 2, 5, 4],
      );

      final saved = rebuilt(original);
      expect(saved.results, original.results);
      expect(saved.discarded, original.discarded);
      expect(saved.symbolCounts, original.symbolCounts);
      expect(saved.total, original.total);

      final table = DiceTable([5, 2, 5, 3, 1]);
      final exploded = await applyActions(saved, explode, roller: table.roller);
      expect(shown(exploded.results.take(2)), ['explosive strife', 'success']);

      final pushed = await reroll(
        rebuilt(exploded),
        lockWhere: (die) => die.success || shows(die, 'explosive'),
        roller: table.roller,
      );
      expect(
        [for (final request in table.requests) request.split(' ').first],
        ['1dring', '1dring', '1dring', '1d6', '1dfate'],
      );
      expect(positions(pushed.results), [6, 2, 5, 6, null, 1, null]);
      expect(pushed.groups!['Fate']!.total, 2);
      expect(pushed.successCount, 1);
    });

    test('keep every face, with 0 apart from no number', () {
      for (final die in [
        ...allDice,
        NamedDie('eye', [DieFace(number: 0), DieFace()]),
      ]) {
        final json = jsonDecode(jsonEncode(die.toJson()));

        expect(NamedDie.fromJson(json as Map<String, dynamic>), die);
      }
    });

    test('have symbol counts for the roll and each group', () async {
      final json = (await roll('"A": 1dring, "B": 1d6', [4, 2])).toJson();

      expect(json['symbolCounts'], {'success': 1, 'strife': 1});
      final groups = json['groups'] as Map<String, dynamic>;
      expect((groups['A'] as Map<String, dynamic>)['symbolCounts'], {
        'success': 1,
        'strife': 1,
      });
      expect(groups['B'], isNot(contains('symbolCounts')));
    });

    test('of number dice have no new keys', () async {
      final json = jsonEncode(
        (await roll('"A": 2d6#s6 + 1dF, "B": 1d[2,3] + 1D66', [
          6,
          1,
          -1,
          3,
          2,
          5,
        ])).toJson(),
      );

      for (final key in ['namedDie', 'position', 'symbolCounts']) {
        expect(json, isNot(contains('"$key"')));
      }
    });

    test('a position outside the saved die is refused', () {
      for (final position in [0, 7]) {
        expect(
          () => RolledDie.named(die: ring, position: position),
          throwsRangeError,
        );
      }
    });
  });
}
