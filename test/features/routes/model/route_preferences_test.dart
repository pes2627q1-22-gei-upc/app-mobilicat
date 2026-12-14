import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const _a = ItineraryPlace(name: 'A', point: LatLng(41.38, 2.16));
const _b = ItineraryPlace(name: 'B', point: LatLng(41.40, 2.17));

/// Itinerari de prova: a peu [walkMeters] i després un tram per a cada
/// mitjà de [modes], tots de 10 minuts. Arriba a les 9:00 + [arrivalMinute].
Itinerary _itinerary({
  required List<LegMode> modes,
  double walkMeters = 200,
  int arrivalMinute = 30,
}) {
  final end = DateTime(2026, 12, 3, 9, arrivalMinute);
  final start = end.subtract(Duration(minutes: 10 * (modes.length + 1)));
  DateTime at(int index) => start.add(Duration(minutes: 10 * index));

  return Itinerary(
    legs: [
      ItineraryLeg(
        mode: LegMode.walk,
        from: _a,
        to: _b,
        startTime: at(0),
        endTime: at(1),
        distanceMeters: walkMeters,
      ),
      for (final (index, mode) in modes.indexed)
        ItineraryLeg(
          mode: mode,
          from: _b,
          to: _a,
          startTime: at(index + 1),
          endTime: at(index + 2),
        ),
    ],
  );
}

void main() {
  group('RoutePreferences', () {
    test('per defecte: la més ràpida, tots els mitjans i sense filtres', () {
      const preferences = RoutePreferences.defaults;

      expect(preferences.priority, RoutePriority.fastest);
      expect(preferences.allowsAllModes, isTrue);
      expect(preferences.wheelchairAccessible, isFalse);
      expect(preferences.isDefault, isTrue);
      expect(preferences.activeCount, 0);
    });

    test('compta les preferències que no són per defecte', () {
      const preferences = RoutePreferences(
        priority: RoutePriority.lessWalking,
        allowedModes: {LegMode.subway, LegMode.bus},
        wheelchairAccessible: true,
      );

      expect(preferences.isDefault, isFalse);
      expect(preferences.activeCount, 3);
    });

    test('són iguals amb els mateixos mitjans en un altre ordre', () {
      expect(
        const RoutePreferences(allowedModes: {LegMode.bus, LegMode.subway}),
        const RoutePreferences(allowedModes: {LegMode.subway, LegMode.bus}),
      );
      expect(
        const RoutePreferences(allowedModes: {LegMode.bus, LegMode.subway})
            .hashCode,
        const RoutePreferences(allowedModes: {LegMode.subway, LegMode.bus})
            .hashCode,
      );
    });

    group('toQueryParameters', () {
      test('les per defecte no afegeixen cap paràmetre', () {
        expect(RoutePreferences.defaults.toQueryParameters(), isEmpty);
      });

      test('envia la prioritat, els mitjans i l’accessibilitat', () {
        const preferences = RoutePreferences(
          priority: RoutePriority.fewestTransfers,
          allowedModes: {LegMode.bus, LegMode.subway},
          wheelchairAccessible: true,
        );

        expect(preferences.toQueryParameters(), {
          'routingPreference': 'FEWEST_TRANSFERS',
          // Sempre en el mateix ordre, encara que el conjunt sigui un altre.
          'transitModes': 'SUBWAY,BUS',
          'wheelchair': 'true',
        });
      });
    });

    group('apply', () {
      test('la més ràpida ordena per hora d’arribada', () {
        final late = _itinerary(modes: [LegMode.bus], arrivalMinute: 40);
        final early = _itinerary(modes: [LegMode.subway], arrivalMinute: 20);

        expect(RoutePreferences.defaults.apply([late, early]), [early, late]);
      });

      test('menys transbords posa primer la que en té menys', () {
        final twoTransfers = _itinerary(
          modes: [LegMode.subway, LegMode.bus, LegMode.subway],
          arrivalMinute: 10,
        );
        final direct = _itinerary(modes: [LegMode.bus], arrivalMinute: 50);
        final oneTransfer = _itinerary(
          modes: [LegMode.subway, LegMode.bus],
          arrivalMinute: 20,
        );

        const preferences = RoutePreferences(
          priority: RoutePriority.fewestTransfers,
        );

        expect(preferences.apply([twoTransfers, direct, oneTransfer]), [
          direct,
          oneTransfer,
          twoTransfers,
        ]);
      });

      test('menys caminar posa primer la que camina menys', () {
        final longWalk = _itinerary(
          modes: [LegMode.subway],
          walkMeters: 900,
          arrivalMinute: 10,
        );
        final shortWalk = _itinerary(
          modes: [LegMode.bus],
          walkMeters: 100,
          arrivalMinute: 40,
        );

        const preferences = RoutePreferences(
          priority: RoutePriority.lessWalking,
        );

        expect(preferences.apply([longWalk, shortWalk]), [shortWalk, longWalk]);
      });

      test('a igualtat, la que arriba abans', () {
        final later = _itinerary(modes: [LegMode.bus], arrivalMinute: 45);
        final sooner = _itinerary(modes: [LegMode.subway], arrivalMinute: 15);

        const preferences = RoutePreferences(
          priority: RoutePriority.fewestTransfers,
        );

        expect(preferences.apply([later, sooner]), [sooner, later]);
      });

      test('treu les rutes amb un mitjà no permès', () {
        final metro = _itinerary(modes: [LegMode.subway]);
        final bus = _itinerary(modes: [LegMode.bus]);
        final metroAndBus = _itinerary(modes: [LegMode.subway, LegMode.bus]);
        final onlyWalking = _itinerary(modes: []);

        const preferences = RoutePreferences(allowedModes: {LegMode.subway});

        expect(preferences.apply([metro, bus, metroAndBus, onlyWalking]), [
          onlyWalking,
          metro,
        ]);
      });
    });

    group('compte (#301)', () {
      test('es diuen com els paràmetres de GET /routes', () {
        const preferences = RoutePreferences(
          priority: RoutePriority.fewestTransfers,
          allowedModes: {LegMode.tram, LegMode.subway},
          wheelchairAccessible: true,
          useBikeShare: true,
        );

        expect(preferences.toAccountJson(), {
          'routingPreference': 'FEWEST_TRANSFERS',
          'transitModes': ['SUBWAY', 'TRAM'],
          'wheelchair': true,
          'useOwnBike': false,
          'useBikeShare': true,
        });
        expect(
          RoutePreferences.fromAccountJson(preferences.toAccountJson()),
          preferences,
        );
      });

      test('les per defecte porten tots els mitjans', () {
        final json = RoutePreferences.defaults.toAccountJson();

        expect(json['transitModes'], [
          'SUBWAY',
          'BUS',
          'RAIL',
          'TRAM',
          'FUNICULAR',
          'FERRY',
        ]);
        expect(
          RoutePreferences.fromAccountJson(json),
          RoutePreferences.defaults,
        );
      });

      test('el que l’app no coneix queda amb el valor per defecte', () {
        expect(
          RoutePreferences.fromAccountJson(const {
            'routingPreference': 'CHEAPEST',
            'transitModes': ['TELEPORT'],
          }),
          RoutePreferences.defaults,
        );
      });

      test('null si el backend encara no les té', () {
        expect(RoutePreferences.fromAccountJson(null), isNull);
        expect(
          RoutePreferences.fromAccountJson(const {'language': 'ca'}),
          isNull,
        );
      });
    });

    group('JSON', () {
      test('es pot desar i tornar a llegir', () {
        const preferences = RoutePreferences(
          priority: RoutePriority.lessWalking,
          allowedModes: {LegMode.rail, LegMode.tram},
          wheelchairAccessible: true,
        );

        expect(RoutePreferences.fromJson(preferences.toJson()), preferences);
      });

      test('el que no és vàlid queda amb el valor per defecte', () {
        expect(RoutePreferences.fromJson(null), RoutePreferences.defaults);
        expect(
          RoutePreferences.fromJson(const {
            'priority': 'molt-rapida',
            'allowedModes': ['walk', 'cotxe', 3],
            'wheelchairAccessible': 'sí',
          }),
          RoutePreferences.defaults,
        );
      });
    });
  });
}
