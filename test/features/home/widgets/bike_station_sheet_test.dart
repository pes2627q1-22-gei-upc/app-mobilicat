import 'dart:convert';

import 'package:app_mobilicat/features/home/model/bike_station_model.dart';
import 'package:app_mobilicat/features/home/services/bike_stations_api_service.dart';
import 'package:app_mobilicat/features/home/widgets/bike_station_sheet.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/widgets/itinerary_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../routes/fixtures/multimodal_fixture.dart';

Map<String, dynamic> _json({
  int bikes = 6,
  int docks = 9,
  bool renting = true,
  bool returning = true,
  bool live = true,
  int? bikesDisabled,
  int? docksDisabled,
}) => {
  'stationId': 'st-101',
  'agencyId': 'bicing',
  'name': 'Pl. Espanya',
  'capacity': 15,
  'geom': {
    'type': 'Point',
    'coordinates': [2.149, 41.375],
  },
  'status': live
      ? {
          'numBikesAvailable': bikes,
          'numDocksAvailable': docks,
          'isRenting': renting,
          'isReturning': returning,
          'status': 'IN_SERVICE',
          'numBikesDisabled': ?bikesDisabled,
          'numDocksDisabled': ?docksDisabled,
        }
      : null,
};

BikeStationsApiService _api(Map<String, dynamic> body) =>
    BikeStationsApiService(
      client: MockClient(
        (_) async => http.Response.bytes(utf8.encode(jsonEncode(body)), 200),
      ),
    );

/// Estacions de bici compartida al mapa (US #21).
void main() {
  group('BikeStation', () {
    test('amb estat en temps real', () {
      final station = BikeStation.fromJson(_json());
      expect(station.hasLiveStatus, isTrue);
      expect(station.canRent, isTrue);
      expect(station.canReturn, isTrue);
      expect(station.statusLabel, 'En servei');
    });

    test('sense bicis o sense lloc', () {
      expect(BikeStation.fromJson(_json(bikes: 0)).canRent, isFalse);
      expect(BikeStation.fromJson(_json(renting: false)).canRent, isFalse);
      expect(BikeStation.fromJson(_json(docks: 0)).canReturn, isFalse);
    });

    test('sense estat no se sap res', () {
      final station = BikeStation.fromJson(_json(live: false));
      expect(station.hasLiveStatus, isFalse);
      expect(station.canRent, isFalse);
      expect(station.statusLabel, 'Sense dades en temps real');
      expect(station.location.latitude, 41.375);
    });
  });

  testWidgets('el marcador mostra les bicis i és gris si no n’hi ha', (
    tester,
  ) async {
    Future<void> pump(BikeStation station) => tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox.square(
            dimension: BikeStationMarker.size,
            child: BikeStationMarker(station: station),
          ),
        ),
      ),
    );

    Color circleColor() {
      final circle = tester
          .widgetList<Container>(find.byType(Container))
          .map((container) => container.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((decoration) => decoration.shape == BoxShape.circle);
      return circle.color!;
    }

    await pump(BikeStation.fromJson(_json()));
    expect(find.text('6'), findsOneWidget);
    expect(circleColor(), bikeStationColor);

    await pump(BikeStation.fromJson(_json(bikes: 0)));
    expect(find.text('0'), findsOneWidget);
    expect(circleColor(), isNot(bikeStationColor));

    await pump(BikeStation.fromJson(_json(live: false)));
    expect(find.text('0'), findsNothing);
  });

  testWidgets('la fitxa s’actualitza en obrir-la i avisa si no n’hi ha', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BikeStationSheet(
            station: BikeStation.fromJson(_json()),
            service: _api(_json(bikes: 0, docks: 4)),
          ),
        ),
      ),
    );
    // Abans de la resposta: les xifres del mapa.
    expect(
      find.descendant(
        of: find.byKey(BikeStationSheet.bikesKey),
        matching: find.text('6'),
      ),
      findsOneWidget,
    );

    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();

    expect(
      find.descendant(
        of: find.byKey(BikeStationSheet.bikesKey),
        matching: find.text('0'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(BikeStationSheet.docksKey),
        matching: find.text('4'),
      ),
      findsOneWidget,
    );
    expect(find.text('Ara no s’hi pot agafar cap bici.'), findsOneWidget);
    expect(find.text('Ara no s’hi pot deixar cap bici.'), findsNothing);
    expect(find.textContaining('15 ancoratges'), findsOneWidget);
  });

  group('fitxa de l’estació', () {
    Future<void> pumpSheet(
      WidgetTester tester,
      Map<String, dynamic> station, {
      Map<String, dynamic>? fresh,
      ValueChanged<BikeStation>? onUpdated,
      MockClient? client,
      double textScale = 1,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 640),
              textScaler: TextScaler.linear(textScale),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: BikeStationSheet(
                  station: BikeStation.fromJson(station),
                  onUpdated: onUpdated,
                  service: client == null
                      ? _api(fresh ?? station)
                      : BikeStationsApiService(client: client),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }

    testWidgets('avisa el mapa amb cada actualització, també cada 30 s', (
      tester,
    ) async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response.bytes(
          utf8.encode(jsonEncode(_json(bikes: calls))),
          200,
        );
      });
      final updates = <BikeStation>[];

      await pumpSheet(tester, _json(), client: client, onUpdated: updates.add);
      expect(calls, 1);
      expect(updates.single.bikesAvailable, 1);

      await tester.pump(BikeStationSheet.refreshInterval);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(calls, 2);
      expect(updates.last.bikesAvailable, 2);
      expect(
        find.descendant(
          of: find.byKey(BikeStationSheet.bikesKey),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );

      // En tancar-la, el temporitzador s'atura.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(BikeStationSheet.refreshInterval * 2);
      expect(calls, 2);
    });

    testWidgets('bicis espatllades quan l’operador les diu', (tester) async {
      await pumpSheet(tester, _json(bikesDisabled: 3, docksDisabled: 2));

      expect(
        find.descendant(
          of: find.byKey(BikeStationSheet.disabledKey),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
      expect(find.text('Bicis espatllades'), findsOneWidget);
      expect(find.text('Espatllades o fora de servei'), findsNothing);
      expect(find.byKey(BikeStationSheet.disabledDocksKey), findsOneWidget);
    });

    testWidgets('sense el nombre exacte, les places no comptades', (
      tester,
    ) async {
      // 15 de capacitat, 4 bicis i 6 llocs: en falten 5.
      await pumpSheet(tester, _json(bikes: 4, docks: 6));

      expect(find.text('Espatllades o fora de servei'), findsOneWidget);
      expect(find.text('Bicis espatllades'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(BikeStationSheet.disabledKey),
          matching: find.text('5'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('amb 0 espatllades també es mostra', (tester) async {
      await pumpSheet(tester, _json(bikesDisabled: 0));
      expect(
        find.descendant(
          of: find.byKey(BikeStationSheet.disabledKey),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('sense dades en temps real no hi ha comptador', (tester) async {
      await pumpSheet(tester, _json(live: false));
      expect(find.byKey(BikeStationSheet.disabledKey), findsNothing);
    });

    testWidgets('als 360 px i amb text gran no desborda', (tester) async {
      await pumpSheet(
        tester,
        _json(bikes: 12, docks: 1, bikesDisabled: 140, docksDisabled: 20),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(BikeStationSheet.disabledKey), findsOneWidget);
    });
  });

  testWidgets('sense dades en temps real no mostra xifres', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BikeStationSheet(
            station: BikeStation.fromJson(_json(live: false)),
            service: _api(_json(live: false)),
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();

    expect(find.text('—'), findsNWidgets(2));
    expect(find.textContaining('no informa'), findsOneWidget);
  });

  testWidgets('el detall de la ruta diu les bicis i els llocs de les '
      'estacions', (tester) async {
    final itinerary = bikeShareItinerary();
    final legs = [...itinerary.legs];
    legs[1] = legs[1].withPlaces(
      from: legs[1].from.withBikeAvailability(
        const BikeAvailability(bikes: 7, docks: 2),
      ),
      to: legs[1].to.withBikeAvailability(
        const BikeAvailability(bikes: 1, docks: 3),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ItineraryTimeline(itinerary: Itinerary(legs: legs)),
          ),
        ),
      ),
    );

    expect(find.text('7 bicis disponibles ara'), findsOneWidget);
    expect(find.text('3 llocs lliures ara'), findsOneWidget);
  });
}
