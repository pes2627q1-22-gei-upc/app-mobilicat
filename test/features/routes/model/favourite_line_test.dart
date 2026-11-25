import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const line = FavouriteLine(
    agencyId: 'tmb',
    routeId: 'r3',
    name: 'L3',
    colorValue: 0xFF1EB53A,
    transportType: 'subway',
    operatorName: 'TMB',
  );

  test('toJson i fromJson són inversos', () {
    final copy = FavouriteLine.fromJson(line.toJson());

    expect(copy, line);
    expect(copy.name, 'L3');
    expect(copy.colorValue, 0xFF1EB53A);
    expect(copy.transportType, 'subway');
    expect(copy.operatorName, 'TMB');
  });

  test('el tipus de transport i l’operador són opcionals', () {
    final copy = FavouriteLine.fromJson(const {
      'agencyId': 'tmb',
      'routeId': 'r3',
      'name': 'L3',
      'colorValue': 1,
    });

    expect(copy.transportType, isNull);
    expect(copy.operatorName, isNull);
  });

  test('la identitat és agencyId + routeId', () {
    const same = FavouriteLine(
      agencyId: 'tmb',
      routeId: 'r3',
      name: 'Un altre nom',
      colorValue: 0,
    );
    const otherAgency = FavouriteLine(
      agencyId: 'fgc',
      routeId: 'r3',
      name: 'L3',
      colorValue: 0xFF1EB53A,
    );

    expect(same, line);
    expect(same.hashCode, line.hashCode);
    expect(otherAgency, isNot(line));
    expect(
      FavouriteLine.keyOf('a', 'b/c'),
      isNot(FavouriteLine.keyOf('a/b', 'c')),
    );
  });

  test('rebutja dades malformades amb FormatException', () {
    final valid = line.toJson();
    final broken = <Map<String, dynamic>>[
      {...valid, 'agencyId': null},
      {...valid, 'agencyId': ''},
      {...valid, 'routeId': 3},
      {...valid, 'name': ''},
      {...valid, 'colorValue': '0xFF000000'},
      {...valid}..remove('colorValue'),
    ];

    for (final json in broken) {
      expect(
        () => FavouriteLine.fromJson(json),
        throwsFormatException,
        reason: '$json',
      );
    }
  });
}
