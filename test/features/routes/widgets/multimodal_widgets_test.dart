import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/widgets/itinerary_layer.dart';
import 'package:app_mobilicat/features/home/widgets/route_options_sheet.dart';
import 'package:app_mobilicat/features/routes/model/itinerary.dart';
import 'package:app_mobilicat/features/routes/model/route_preferences.dart';
import 'package:app_mobilicat/features/routes/view/route_detail_screen.dart';
import 'package:app_mobilicat/features/routes/view/route_results_screen.dart';
import 'package:app_mobilicat/features/routes/widgets/itinerary_timeline.dart';
import 'package:app_mobilicat/features/routes/widgets/multimodal_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/multimodal_fixture.dart';

Widget _app(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

/// Pantalles de les rutes multimodals, bici + transport públic (US #21).
void main() {
  group('selector de bici (#115)', () {
    testWidgets('canvia les preferències en tocar els xips', (tester) async {
      final changes = <RoutePreferences>[];
      await tester.pumpWidget(
        _app(
          RouteOptionsSheet(
            options: const [],
            isLoading: false,
            onPreferencesChanged: changes.add,
          ),
        ),
      );

      expect(find.text('Combina amb:'), findsOneWidget);
      await tester.tap(find.byKey(RouteOptionsSheet.bikeShareChipKey));
      expect(changes.single.useBikeShare, isTrue);
      expect(changes.single.useOwnBike, isFalse);

      await tester.tap(find.byKey(RouteOptionsSheet.ownBikeChipKey));
      expect(changes.last.useOwnBike, isTrue);
    });

    testWidgets('el xip triat es veu seleccionat', (tester) async {
      await tester.pumpWidget(
        _app(
          RouteOptionsSheet(
            options: const [],
            isLoading: false,
            preferences: const RoutePreferences(useBikeShare: true),
            onPreferencesChanged: (_) {},
          ),
        ),
      );
      final chip = tester.widget<FilterChip>(
        find.byKey(RouteOptionsSheet.bikeShareChipKey),
      );
      expect(chip.selected, isTrue);
      // Les bicis no fan sortir el resum de preferències.
      expect(find.byKey(RouteOptionsSheet.preferencesSummaryKey), findsNothing);
    });

    testWidgets('sense callback no surt el selector', (tester) async {
      await tester.pumpWidget(
        _app(const RouteOptionsSheet(options: [], isLoading: false)),
      );
      expect(find.text('Combina amb:'), findsNothing);
    });

    testWidgets('mostra l’opció de bici compartida i el transport amb bici', (
      tester,
    ) async {
      final itinerary = bikeShareItinerary();
      await tester.pumpWidget(
        _app(
          RouteOptionsSheet(
            isLoading: false,
            options: [
              RouteOption(
                mode: TravelMode.transit,
                duration: itinerary.duration,
                itineraries: [itinerary],
              ),
              const RouteOption(
                mode: TravelMode.bikeShare,
                unavailableReason: 'Cap ruta',
              ),
            ],
          ),
        ),
      );

      expect(find.text('Bici compartida'), findsOneWidget);
      expect(find.textContaining('amb bici'), findsOneWidget);
    });
  });

  group('detall pas a pas (#118)', () {
    testWidgets('on s’agafa i es deixa la bici, i els canvis de mitjà', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(ItineraryTimeline(itinerary: bikeShareItinerary())),
      );

      expect(
        find.text('Agafa una bici a Bicing 101 - Pl. Espanya'),
        findsOneWidget,
      );
      expect(find.text('En bici compartida 10 min'), findsOneWidget);
      expect(
        find.text('Deixa la bici a Bicing 202 - Catalunya'),
        findsOneWidget,
      );
      expect(find.byType(BikeStopMarker), findsNWidgets(2));
      // Caminar de l'estació de bicis al metro és un canvi: bici → metro.
      expect(find.text('Transbord · camina 2 min'), findsOneWidget);
      final change = tester.widget<ModeChangeIndicator>(
        find.byType(ModeChangeIndicator),
      );
      expect(change.from.mode, LegMode.bikeShare);
      expect(change.to.mode, LegMode.subway);
      // El destí final surt encara que l'últim tram no sigui a peu.
      expect(find.text('Feina'), findsOneWidget);
    });

    testWidgets('bici pròpia: un sol pas, sense estacions', (tester) async {
      final legs = bikeShareItinerary().legs;
      final ownBike = Itinerary(
        legs: [
          ItineraryLeg(
            mode: LegMode.bike,
            from: legs.first.from,
            to: legs.last.to,
            startTime: legs.first.startTime,
            endTime: legs.first.startTime.add(const Duration(minutes: 18)),
            distanceMeters: 4200,
          ),
        ],
      );
      await tester.pumpWidget(_app(ItineraryTimeline(itinerary: ownBike)));

      expect(find.text('En bici 18 min'), findsOneWidget);
      expect(find.textContaining('4,2 km'), findsOneWidget);
      expect(find.byType(BikeStopMarker), findsNothing);
      expect(find.text('Feina'), findsOneWidget);
    });
  });

  testWidgets('el resum de l’itinerari mostra la bici i la línia en ordre', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RouteResultsScreen(
          itineraries: [bikeShareItinerary()],
          title: 'Transport públic',
          originName: 'Casa',
          destinationName: 'Feina',
          userIncidents: const [],
        ),
      ),
    );

    expect(find.byType(LegModeChip), findsOneWidget);
    expect(find.byType(LineBadge), findsOneWidget);
    expect(find.textContaining('2,6 km en bici'), findsOneWidget);
  });

  testWidgets('al mapa la bici va amb traços i marcadors d’estació (#116)', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RouteDetailScreen(
          itinerary: bikeShareItinerary(),
          showMapTiles: false,
          userIncidents: const [],
        ),
      ),
    );
    await tester.pump();

    final layers = tester
        .widgetList<ItineraryLayer>(find.byType(ItineraryLayer))
        .toList();
    expect(layers.map((layer) => layer.legs.single.mode), [
      ItineraryLayer.walkMode,
      ItineraryLayer.bikeMode,
      ItineraryLayer.walkMode,
      'TRANSIT',
      ItineraryLayer.walkMode,
    ]);
    expect(layers[1].lineColor, LegMode.bikeShare.color);

    final dashed = tester
        .widgetList<PolylineLayer>(find.byType(PolylineLayer))
        .elementAt(1)
        .polylines
        .last
        .pattern;
    expect(dashed, isNot(const StrokePattern.solid()));
    expect(
      find.descendant(
        of: find.byType(FlutterMap),
        matching: find.byType(BikeStopMarker),
      ),
      findsNWidgets(2),
    );
  });
}
