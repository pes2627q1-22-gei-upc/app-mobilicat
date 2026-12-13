import 'package:app_mobilicat/features/routes/model/route_reliability.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lectura de la fiabilitat de `GET /routes` (US #34).
void main() {
  test('llegeix la puntuació, el nivell i els factors', () {
    final reliability = RouteReliability.tryParse({
      'score': 66,
      'level': 'MEDIUM',
      'factors': [
        {'factor': 'PUNCTUALITY', 'value': null, 'penalty': 0},
        {'factor': 'TRANSFERS', 'value': 1, 'penalty': 5},
        // Un factor nou que l'app no coneix i un de mal format.
        {'factor': 'WEATHER', 'value': 1, 'penalty': 5},
        'x',
      ],
    })!;

    expect(reliability.score, 66);
    expect(reliability.level, ReliabilityLevel.medium);
    expect(
      [for (final f in reliability.factors) (f.type, f.value, f.penalty)],
      [
        (ReliabilityFactorType.punctuality, null, 0),
        (ReliabilityFactorType.transfers, 1, 5),
      ],
    );
  });

  test('és null si no n’hi ha o no es pot llegir', () {
    for (final bad in [
      null,
      'x',
      <String, Object>{},
      {'score': 50, 'level': 'ALTRES'},
      {'score': '50', 'level': 'LOW'},
    ]) {
      expect(RouteReliability.tryParse(bad), isNull);
    }
  });
}
