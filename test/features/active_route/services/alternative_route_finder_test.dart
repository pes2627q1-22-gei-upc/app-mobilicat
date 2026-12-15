import 'package:app_mobilicat/features/active_route/model/active_route.dart';
import 'package:app_mobilicat/features/active_route/services/alternative_route_finder.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:app_mobilicat/features/routes/services/itineraries_api_service.dart';
import 'package:app_mobilicat/features/routes/services/route_preferences_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/active_route_fixture.dart';

class _FakeItineraries extends ItinerariesApiService {
  List<Itinerary>? options = [];
  LatLng? origin;
  DateTime? at;
  RoutePreferences? preferences;

  @override
  Future<List<Itinerary>> fetchItineraries({
    required LatLng origin,
    required LatLng destination,
    DateTime? at,
    bool arriveBy = false,
    RoutePreferences preferences = RoutePreferences.defaults,
    DateTime? targetArrival,
    String? modes,
    Duration? timeout,
  }) async {
    this.origin = origin;
    this.at = at;
    this.preferences = preferences;
    return options ??
        (throw const ItinerariesException(ItinerariesErrorKind.connection));
  }
}

/// Alternativa a la ruta activa (#308).
void main() {
  const here = LatLng(41.4, 2.1);
  late _FakeItineraries itineraries;

  Future<Itinerary?> find(
    Itinerary itinerary, {
    Map<String, dynamic>? affectation,
    LatLng? location = here,
  }) =>
      AlternativeRouteFinder(
        itineraries: itineraries,
        currentLocation: () async => location,
      ).find(
        ActiveRoute(
          id: 'r',
          destinationName: 'Clínic',
          endsAt: itinerary.endTime,
          itinerary: itinerary,
          affectations: [
            RouteAffectation.tryParse(
              affectation ?? affectationJson(type: 'INCIDENT'),
            )!,
          ],
        ),
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    itineraries = _FakeItineraries();
  });

  test('la primera que no passa per la línia afectada', () async {
    final l1 = l3AndL5(line: 'L1');
    itineraries.options = [
      l3AndL5(),
      l3AndL5(line: 'L5', secondLine: 'L3'),
      l1,
    ];
    final found = await find(l3AndL5());
    expect(found?.legs[1].line?.shortName, 'L1');
  });

  test(
    'sempre amb transport públic, encara que en bici s’arribi abans',
    () async {
      await const LocalRoutePreferencesStore().save(
        const RoutePreferences(useOwnBike: true),
      );
      final walk = l3AndL5().legs.first;
      Itinerary street(LegMode mode) => Itinerary(
        legs: [
          ItineraryLeg(
            mode: mode,
            from: walk.from,
            to: walk.to,
            startTime: walk.startTime,
            endTime: walk.endTime,
          ),
        ],
      );
      final streets = [
        street(LegMode.bike),
        street(LegMode.bikeShare),
        street(LegMode.walk),
      ];

      itineraries.options = [...streets, l3AndL5(line: 'L1')];
      expect((await find(l3AndL5()))?.hasTransit, isTrue);
      expect(itineraries.preferences?.useOwnBike, isFalse);
      expect(itineraries.preferences?.useBikeShare, isTrue);

      itineraries.options = streets;
      expect(await find(l3AndL5()), isNull);
    },
  );

  test('respecta els mitjans que l’usuari permet', () async {
    await const LocalRoutePreferencesStore().save(
      const RoutePreferences(allowedModes: {LegMode.bus}),
    );
    itineraries.options = [l3AndL5(line: 'L1')];
    expect(await find(l3AndL5()), isNull);
  });

  test('cap si totes hi passen o no es pot buscar', () async {
    itineraries.options = [l3AndL5()];
    expect(await find(l3AndL5()), isNull);
    itineraries.options = null;
    expect(await find(l3AndL5()), isNull);
  });

  test('per un retard, només si arriba abans', () async {
    // El retard és de 8 minuts.
    itineraries.options = [l3AndL5(line: 'L1', inMinutes: 14)];
    expect(await find(l3AndL5(), affectation: affectationJson()), isNull);
    itineraries.options = [l3AndL5(line: 'L1', inMinutes: 10)];
    expect(await find(l3AndL5(), affectation: affectationJson()), isNotNull);
  });

  test('abans de sortir, des de l’origen; després, des d’on és', () async {
    final planned = l3AndL5();
    await find(planned);
    expect(itineraries.origin, planned.origin.point);
    expect(itineraries.at, planned.startTime);

    final started = l3AndL5(inMinutes: -5);
    await find(started);
    expect(itineraries.origin, here);
    expect(itineraries.at, isNull);

    // Sense ubicació, des de la parada del tram que fa ara.
    await find(started, location: null);
    expect(itineraries.origin, started.legs[1].from.point);
  });
}
