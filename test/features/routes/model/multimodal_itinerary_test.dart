import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/itinerary_json.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/multimodal_fixture.dart';

/// Rutes multimodals, bici + transport públic (US #21).
void main() {
  group('lectura de GET /routes', () {
    test('llegeix els trams en bici compartida i les estacions', () {
      final itinerary = parseRoute(bikeShareThenSubwayRoute())!;

      expect(itinerary.legs.map((leg) => leg.mode), [
        LegMode.walk,
        LegMode.bikeShare,
        LegMode.walk,
        LegMode.subway,
        LegMode.walk,
      ]);
      final bike = itinerary.legs[1];
      expect(bike.from.name, 'Bicing 101 - Pl. Espanya');
      expect(bike.from.stationId, 'st-101');
      expect(bike.from.isBikeStation, isTrue);
      expect(bike.to.stationId, 'st-202');
      expect(bike.distanceMeters, 2600);
      expect(bike.points, hasLength(2));
      expect(bike.line, isNull);
      expect(itinerary.legs[3].from.isBikeStation, isFalse);
    });

    test('llegeix la bici pròpia', () {
      final itinerary = parseRoute(ownBikeRoute())!;
      expect(itinerary.legs.single.mode, LegMode.bike);
    });

    test('descarta les rutes amb un mitjà que l’app no ofereix', () {
      expect(parseRoute(carRoute()), isNull);
      expect(
        parseRoutes({
          'routes': [carRoute(), ownBikeRoute()],
        }),
        hasLength(1),
      );
    });
  });

  group('Itinerary', () {
    test('una ruta amb bici i metro és multimodal', () {
      final itinerary = parseRoute(bikeShareThenSubwayRoute())!;

      expect(itinerary.isMultimodal, isTrue);
      expect(itinerary.usesBikeShare, isTrue);
      expect(itinerary.usesOwnBike, isFalse);
      expect(itinerary.mainMode, LegMode.subway);
      expect(itinerary.bikeDistanceMeters, 2600);
      // La bici no és ni a peu ni transport públic.
      expect(itinerary.walkDistanceMeters, 620);
      expect(itinerary.transitLegs, hasLength(1));
      expect(itinerary.transfers, 0);
    });

    test('el mitjà principal sense transport públic', () {
      expect(parseRoute(bikeShareOnlyRoute())!.mainMode, LegMode.bikeShare);
      expect(parseRoute(ownBikeRoute())!.mainMode, LegMode.bike);
      expect(parseRoute(walkOnlyRoute())!.mainMode, LegMode.walk);
      expect(parseRoute(bikeShareOnlyRoute())!.isMultimodal, isFalse);
    });

    test('els nous mitjans són de carrer, amb color i icona propis', () {
      for (final mode in [LegMode.bike, LegMode.bikeShare]) {
        expect(mode.isTransit, isFalse);
        expect(mode.isStreet, isTrue);
        expect(mode.isCycling, isTrue);
      }
      expect(LegMode.walk.isCycling, isFalse);
      expect(LegMode.bus.isStreet, isFalse);
      expect(LegMode.bike.color, isNot(LegMode.bikeShare.color));
      expect(LegMode.bike.icon, isNot(LegMode.bikeShare.icon));
      expect(LegMode.bikeShare.label, 'Bici compartida');
    });

    test('posar nom a l’origen conserva l’estació', () {
      final named = bikeShareItinerary().withEndpointNames(
        origin: 'Origen',
        destination: 'Destí',
      );
      expect(named.legs[1].from.stationId, 'st-101');
    });
  });

  group('RoutePreferences i la bici', () {
    test('modes de GET /routes segons el selector', () {
      // La bici compartida va activada per defecte.
      expect(
        RoutePreferences.defaults.apiModes,
        'WALK,PUBLIC_TRANSPORT,BIKE_SHARE',
      );
      expect(
        const RoutePreferences(useBikeShare: false).apiModes,
        'WALK,PUBLIC_TRANSPORT',
      );
      expect(
        const RoutePreferences(useOwnBike: true).apiModes,
        'WALK,PUBLIC_TRANSPORT,BIKE_SHARE,BIKE',
      );
    });

    test('es desen i es llegeixen', () {
      const preferences = RoutePreferences(useOwnBike: true);
      final read = RoutePreferences.fromJson(preferences.toJson());
      expect(read, preferences);
      expect(read.useBikeShare, isTrue);

      // Un «no» explícit es respecta.
      const noBikes = RoutePreferences(useBikeShare: false);
      expect(RoutePreferences.fromJson(noBikes.toJson()), noBikes);
      expect(RoutePreferences.fromJson(const {}).useBikeShare, isTrue);
    });

    test('la bici compartida va activada per defecte', () {
      expect(RoutePreferences.defaults.useBikeShare, isTrue);
      expect(RoutePreferences.defaults.isDefault, isTrue);
      expect(RoutePreferences.defaults.activeCount, 0);
      // Desactivar-la tampoc és una «preferència activa».
      const off = RoutePreferences(useBikeShare: false);
      expect(off.isDefault, isTrue);
      expect(off.activeCount, 0);
      expect(off, isNot(RoutePreferences.defaults));
    });

    test('no compten com a preferència al botó ni al resum', () {
      const preferences = RoutePreferences(useOwnBike: true);
      expect(preferences.isDefault, isTrue);
      expect(preferences.activeCount, 0);
      expect(preferences, isNot(RoutePreferences.defaults));
    });
  });
}
