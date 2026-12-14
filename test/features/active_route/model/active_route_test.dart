import 'package:app_mobilicat/features/active_route/model/active_route.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/active_route_fixture.dart';

void main() {
  for (final (json, title) in [
    (affectationJson(), 'L3: 8 min de retard'),
    (
      affectationJson(type: 'CANCELLATION', delaySeconds: null),
      'L3: el teu viatge no passa',
    ),
    (
      affectationJson(type: 'ALERT', description: 'Obres'),
      'L3: avís de l’operador',
    ),
    (
      affectationJson(type: 'INCIDENT', incidentType: 'SERVICE_CUT'),
      'L3: Tall de servei',
    ),
  ]) {
    test('${json['type']}: $title', () {
      expect(RouteAffectation.tryParse(json)?.title, title);
    });
  }

  test('el que no coneix no trenca la resta', () {
    final route = ActiveRoute.fromJson({
      'activeRouteId': 'r',
      'destinationName': 'Clínic',
      'endsAt': '2026-12-14T10:00:00Z',
      'affectations': [
        affectationJson(type: 'METEORIT'),
        'x',
        const {'id': 'y'},
        affectationJson(),
      ],
    });
    expect(route.affectations.single.id, 'delay:1');
    expect(() => ActiveRoute.fromJson(const {}), throwsFormatException);
  });
}
