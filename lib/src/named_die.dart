import 'package:equatable/equatable.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';

import 'package:mythic_dice_parser/src/dice_roller.dart';

/// One face of a [NamedDie]: an optional number and any number of symbols.
class DieFace extends Equatable {
  /// Creates a face. Without arguments it is blank.
  new({this.number, Iterable<String> symbols = const []})
    : symbols = IList(symbols);

  /// Reads what [toJson] wrote.
  factory fromJson(Map<String, dynamic> json) => DieFace(
    number: json['number'] as int?,
    symbols: (json['symbols'] as List<dynamic>? ?? const []).cast<String>(),
  );

  /// The number the face shows, or `null` when it shows none. A face that
  /// shows 0 has the number 0.
  final int? number;

  /// The ids of the symbols the face shows, which the app maps to pictures.
  /// A symbol the face shows twice is listed twice.
  final IList<String> symbols;

  @override
  List<Object?> get props => [number, symbols];

  /// Serializes this face to a JSON-compatible map. A blank face is empty.
  Map<String, dynamic> toJson() => {
    'number': ?number,
    if (symbols.isNotEmpty) 'symbols': symbols.toList(growable: false),
  };
}

/// A die whose faces the app defines, with numbers, symbols or both.
///
/// Pass it to `DiceExpression.create`, and the formula rolls it by its
/// [name]: `2dskill`.
class NamedDie extends Equatable {
  /// Creates a die that formulas call [name].
  ///
  /// Throws an [ArgumentError] when a formula could not name the die or it
  /// has fewer than [DiceRoller.minSides] faces. A name has only the letters
  /// a to z, in lowercase. `f` is reserved for fudge dice, and a name of only
  /// `d`s would clash with `2dd%`, which is `2d(1d%)`.
  new(this.name, Iterable<DieFace> faces) : faces = IList(faces) {
    if (!RegExp(r'^(?!(f|d+)$)[a-z]+$').hasMatch(name)) {
      throw ArgumentError.value(
        name,
        'name',
        'Must be lowercase letters a to z, and not f or only ds',
      );
    }
    RangeError.checkValueInInterval(
      this.faces.length,
      DiceRoller.minSides,
      DiceRoller.maxSides,
      'faces',
    );
  }

  /// Creates a die with one number on each face and no symbols.
  factory numbers(String name, Iterable<int> numbers) =>
      NamedDie(name, numbers.map((number) => DieFace(number: number)));

  /// Reads what [toJson] wrote.
  factory fromJson(Map<String, dynamic> json) => NamedDie(
    json['name'] as String,
    (json['faces'] as List<dynamic>).map(
      (face) => DieFace.fromJson(face as Map<String, dynamic>),
    ),
  );

  /// The name of the die in a formula.
  final String name;

  /// The faces. The position of a face is its place here, counted from 1.
  final IList<DieFace> faces;

  /// The number on each of [faces], with 0 for a face without one.
  late final IList<int> faceNumbers = IList(
    faces.map((face) => face.number ?? 0),
  );

  /// The face at [position], counted from 1.
  ///
  /// Throws a [RangeError] when the die has no such face.
  DieFace faceAt(int position) {
    RangeError.checkValueInInterval(position, 1, faces.length, 'position');
    return faces[position - 1];
  }

  @override
  List<Object?> get props => [name, faces];

  /// Serializes this die to a JSON-compatible map.
  Map<String, dynamic> toJson() => {
    'name': name,
    'faces': faces.map((face) => face.toJson()).toList(growable: false),
  };
}
