import 'dart:convert';

import 'package:app_mobilicat/features/routes/model/favourite_line.dart';
import 'package:app_mobilicat/features/routes/services/favourite_lines_local_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _l3 = FavouriteLine(
  agencyId: 'tmb',
  routeId: 'r3',
  name: 'L3',
  colorValue: 0xFF1EB53A,
);
const _h8 = FavouriteLine(
  agencyId: 'tmb',
  routeId: 'h8',
  name: 'H8',
  colorValue: 0xFF0066CC,
  transportType: 'bus',
  operatorName: 'TMB',
);

void main() {
  const storage = FavouriteLinesLocalStorage();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('sense res desat torna una llista buida', () async {
    expect(await storage.load('u1'), isEmpty);
  });

  test('desa i recupera les línies en ordre', () async {
    await storage.save('u1', [_h8, _l3]);

    final loaded = await storage.load('u1');
    expect(loaded, [_h8, _l3]);
    expect(loaded.first.operatorName, 'TMB');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('routes.favourite_lines.v1.u1'), isNotNull);
  });

  test('salta les entrades malformades i les repetides', () async {
    SharedPreferences.setMockInitialValues({
      'routes.favourite_lines.v1.u1': jsonEncode([
        _l3.toJson(),
        'no sóc una línia',
        {'agencyId': 'tmb'},
        {..._h8.toJson(), 'colorValue': 'vermell'},
        _l3.toJson(),
        _h8.toJson(),
      ]),
    });

    expect(await storage.load('u1'), [_l3, _h8]);
  });

  test('un contingut il·legible és un error, no una llista buida', () async {
    SharedPreferences.setMockInitialValues({
      'routes.favourite_lines.v1.u1': '{no és json',
    });
    await expectLater(storage.load('u1'), throwsFormatException);

    SharedPreferences.setMockInitialValues({
      'routes.favourite_lines.v1.u1': '{"a": 1}',
    });
    await expectLater(storage.load('u1'), throwsFormatException);

    SharedPreferences.setMockInitialValues({'routes.favourite_lines.v1.u1': 7});
    await expectLater(storage.load('u1'), throwsFormatException);
  });

  test('cada compte té la seva llista', () async {
    await storage.save('u1', [_l3]);
    await storage.save('u2', [_h8]);

    expect(await storage.load('u1'), [_l3]);
    expect(await storage.load('u2'), [_h8]);
    expect(await storage.load('u3'), isEmpty);
  });
}
