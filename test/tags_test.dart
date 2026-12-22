import 'package:mythic_dice_parser/mythic_dice_parser.dart';
import 'package:test/test.dart';

final NamedDie ring = NamedDie('ring', [
  DieFace(),
  DieFace(symbols: const ['explosive']),
]);

Future<RollSummary> roll(String formula) => DiceExpression.create(
  formula,
  roller: CallbackDiceRoller(
    rollCallback: ({
      required ndice,
      required nsides,
      required min,
      required dieType,
    }) async => List.filled(ndice, 1),
    rollValsCallback: <T>(ndice, vals, {required dieType}) async =>
        List.filled(ndice, vals.first),
  ),
  dice: [ring],
).roll();

void main() {
  group('a tag in parentheses stays with its pool', () {
    for (final operator in [
      '!',
      '!!',
      'r2',
      'c>5',
      'kh2',
      'k2',
      '-l1',
      '->5',
      's',
      'sd',
      '#',
      '#>2',
      '#s6',
      '#cf1',
    ]) {
      test('through $operator', () async {
        final rolled = await roll('(3d6 @keep=2) $operator');
        expect(rolled.detailedResults.tags, {'keep': '2'});

        final labeled = await roll('"A": (3d6 @keep=2) $operator, "B": 1d6');
        expect(labeled.groups!['A']!.tags, {'keep': '2'});
        expect(labeled.groups!['B']!.tags, isNull);
      });
    }

    test('through an explosion on a symbol', () async {
      final rolled = await roll('(2dring @keep=1) !"explosive"');

      expect(rolled.detailedResults.tags, {'keep': '1'});
    });

    test('through {}', () async {
      expect((await roll('{2d6 @keep=1}')).detailedResults.tags, {'keep': '1'});
    });

    test('through several operators, next to an outer tag', () async {
      final rolled = await roll('((4d6 @a=1 @b=1) kh3 #s6) @b=2 @c=3');

      expect(rolled.detailedResults.tags, {'a': '1', 'b': '2', 'c': '3'});
    });

    test('and an outer @push does not raise its limit', () async {
      final rolled = await roll('((3d6 @push=1) kh2) @push=3');

      expect(rolled.detailedResults.tags, {'push': '1'});
      expect(rolled.pushLimit, 1);
    });
  });

  group('a tag does not spread', () {
    test('to the other side of an operator that joins two pools', () async {
      for (final formula in [
        '1d8 + (2d6 @keep=1)',
        '(2d6 @keep=1) + 1d8',
        '10 - (2d6 @keep=1)',
        '1d8kh - (2d6 @keep=1)kh',
        '((1d8 - (2d6 @keep=1)) kh1)',
        '2 * (2d6 @keep=1)',
      ]) {
        final rolled = await roll(formula);
        expect(rolled.detailedResults.tags, isNull, reason: formula);
      }
    });

    test('to the other groups of a sum', () async {
      final rolled = await roll('("A": 1d8 @a=1) + ("B": 2d6 @b=2)');

      expect(rolled.groups!['A']!.tags, {'a': '1'});
      expect(rolled.groups!['B']!.tags, {'b': '2'});
    });

    test('from the target of an operator to its pool', () async {
      expect((await roll('4d6 kh(1d4 @a=1)')).detailedResults.tags, isNull);
    });
  });

  test('a tag on a plain number is in the JSON of that number', () async {
    final sum = await roll('1d8 + (2 @source=bonus)');
    expect(sum.detailedResults.tags, isNull);

    final json = sum.detailedResults.toJson();
    expect((json['right'] as Map<String, dynamic>)['tags'], {
      'source': 'bonus',
    });

    final plain = await roll('1d8 + 2');
    expect(plain.detailedResults.toJson(), isNot(contains('right')));
  });

  test('a comma needs parentheses for a tag on the whole roll', () async {
    final last = await roll('"A": 2d6, "B": 1d8 @a=1');
    expect(last.groups!['A']!.tags, isNull);
    expect(last.groups!['B']!.tags, {'a': '1'});

    final whole = await roll('("A": 2d6, "B": 1d8) @a=1');
    expect(whole.detailedResults.tags, {'a': '1'});
    expect(whole.groups!['A']!.tags, {'a': '1'});
    expect(whole.groups!['B']!.tags, {'a': '1'});
  });

  test('a tag at the end covers a whole sum', () async {
    final rolled = await roll('"A": 5d10 + 4 @keep=3');

    expect(rolled.groups!['A']!.tags, {'keep': '3'});
  });
}
