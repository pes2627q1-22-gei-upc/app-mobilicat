import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/model/stop_model.dart';
import 'package:app_mobilicat/features/home/widgets/map_pick_overlay.dart';
import 'package:app_mobilicat/features/home/widgets/route_options_sheet.dart';
import 'package:app_mobilicat/features/home/widgets/route_planner_panel.dart';
import 'package:app_mobilicat/features/home/widgets/search_bar_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  const here = LatLng(41.3870, 2.1700);

  group('SearchBarWidget', () {
    testWidgets('with onTap it opens the planner instead of typing', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrap(SearchBarWidget(onChanged: (_) {}, onTap: () => taps++)),
      );

      await tester.tap(find.byType(TextField));
      expect(taps, 1);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    });
  });

  group('RoutePlannerPanel', () {
    Widget panel({
      PlannerPlace? origin,
      PlannerPlace? destination,
      PlannerField? editingField,
      VoidCallback? onBack,
      VoidCallback? onSwap,
      ValueChanged<PlannerField>? onStartEditing,
      ValueChanged<String>? onQueryChanged,
    }) {
      return _wrap(
        RoutePlannerPanel(
          origin: origin,
          destination: destination,
          editingField: editingField,
          onBack: onBack ?? () {},
          onSwap: onSwap ?? () {},
          onStartEditing: onStartEditing ?? (_) {},
          onQueryChanged: onQueryChanged ?? (_) {},
        ),
      );
    }

    testWidgets('shows "La teva ubicació" as origin by default', (
      tester,
    ) async {
      await tester.pumpWidget(
        panel(
          origin: PlannerPlace.currentLocation(here),
          editingField: PlannerField.destination,
        ),
      );
      await tester.pump();

      expect(find.text('La teva ubicació'), findsOneWidget);
      expect(find.text('On vols anar?'), findsOneWidget);
    });

    testWidgets('tapping the origin starts editing it', (tester) async {
      PlannerField? edited;
      await tester.pumpWidget(
        panel(
          origin: PlannerPlace.currentLocation(here),
          onStartEditing: (field) => edited = field,
        ),
      );

      await tester.tap(find.byKey(RoutePlannerPanel.originFieldKey));
      expect(edited, PlannerField.origin);
    });

    testWidgets('moves the cursor to the field the planner asks for', (
      tester,
    ) async {
      await tester.pumpWidget(
        panel(
          destination: PlannerPlace.currentLocation(here),
          editingField: PlannerField.destination,
        ),
      );
      await tester.pump();

      await tester.pumpWidget(
        panel(
          destination: PlannerPlace.currentLocation(here),
          editingField: PlannerField.origin,
        ),
      );
      await tester.pump();

      final origin = tester.widget<TextField>(
        find.byKey(RoutePlannerPanel.originFieldKey),
      );
      expect(origin.focusNode!.hasFocus, isTrue);
    });

    testWidgets('typing reports the query', (tester) async {
      String? query;
      await tester.pumpWidget(
        panel(
          editingField: PlannerField.destination,
          onQueryChanged: (value) => query = value,
        ),
      );

      await tester.enterText(
        find.byKey(RoutePlannerPanel.destinationFieldKey),
        'Sants',
      );
      expect(query, 'Sants');
    });

    testWidgets('swap and back buttons call their callbacks', (tester) async {
      var swaps = 0;
      var backs = 0;
      await tester.pumpWidget(
        panel(onSwap: () => swaps++, onBack: () => backs++),
      );

      await tester.tap(find.byTooltip('Intercanvia origen i destí'));
      await tester.tap(find.byTooltip('Enrere'));
      expect(swaps, 1);
      expect(backs, 1);
    });

    testWidgets('shows the new place name when the selection changes', (
      tester,
    ) async {
      await tester.pumpWidget(
        panel(origin: PlannerPlace.currentLocation(here)),
      );

      const stop = Stop(id: '1', name: 'Diagonal', latitude: 41, longitude: 2);
      await tester.pumpWidget(
        panel(
          origin: PlannerPlace.currentLocation(here),
          destination: PlannerPlace.stop(stop),
        ),
      );

      expect(find.text('Diagonal'), findsOneWidget);
    });
  });

  group('PlaceSuggestionsList', () {
    testWidgets('offers current location, map picking and stops', (
      tester,
    ) async {
      var current = 0;
      var pick = 0;
      Stop? selected;
      const stop = Stop(
        id: '1',
        name: 'Diagonal',
        latitude: 41,
        longitude: 2,
        lines: ['L3', 'L5'],
      );

      await tester.pumpWidget(
        _wrap(
          PlaceSuggestionsList(
            stops: const [stop],
            onCurrentLocation: () => current++,
            onPickOnMap: () => pick++,
            onStopSelected: (value) => selected = value,
          ),
        ),
      );

      expect(find.text('L3 · L5'), findsOneWidget);

      await tester.tap(find.text('La teva ubicació'));
      await tester.tap(find.text('Tria al mapa'));
      await tester.tap(find.text('Diagonal'));

      expect(current, 1);
      expect(pick, 1);
      expect(selected, stop);
    });

    testWidgets('mostra una barra de desplaçament i arriba al final', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          PlaceSuggestionsList(
            stops: [
              for (var i = 0; i < 20; i++)
                Stop(id: '$i', name: 'Parada $i', latitude: 41, longitude: 2),
            ],
            onCurrentLocation: () {},
            onPickOnMap: () {},
            onStopSelected: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final bar = tester.widget<Scrollbar>(find.byType(Scrollbar));
      expect(bar.thumbVisibility, isTrue);

      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(find.text('Parada 19').hitTestable(), findsOneWidget);
    });
  });

  group('PlaceSuggestionsList amb el geocodificador', () {
    testWidgets('shows geocoded places and selects one', (tester) async {
      PlannerPlace? selected;
      final place = PlannerPlace.address(
        label: 'la Sagrada Família, Barcelona',
        point: const LatLng(41.4054, 2.1736),
        description: 'Barri · Barcelonès',
      );

      await tester.pumpWidget(
        _wrap(
          PlaceSuggestionsList(
            stops: const [],
            places: [place],
            onCurrentLocation: () {},
            onPickOnMap: () {},
            onStopSelected: (_) {},
            onPlaceSelected: (value) => selected = value,
          ),
        ),
      );

      expect(find.text('Barri · Barcelonès'), findsOneWidget);
      await tester.tap(find.text('la Sagrada Família, Barcelona'));
      expect(selected, place);
    });

    testWidgets('shows the distance and the source of the results', (
      tester,
    ) async {
      Widget list({required bool fromUser}) => _wrap(
        PlaceSuggestionsList(
          stops: const [],
          places: [
            PlannerPlace.address(
              label: 'Carrer Major, Girona',
              point: const LatLng(41.98, 2.82),
              description: 'Adreça',
              distanceMeters: 350,
            ),
            PlannerPlace.address(
              label: 'Carrer Major, Blanes',
              point: const LatLng(41.67, 2.79),
              distanceMeters: 34210,
            ),
          ],
          placesAttribution: '© ICGC',
          distancesFromUser: fromUser,
          onCurrentLocation: () {},
          onPickOnMap: () {},
          onStopSelected: (_) {},
        ),
      );

      await tester.pumpWidget(list(fromUser: true));
      expect(find.text('Adreça · a 350 m'), findsOneWidget);
      expect(find.text('a 34,2 km'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('© ICGC')).dy,
        greaterThan(tester.getTopLeft(find.text('a 34,2 km')).dy),
      );

      // Sense la ubicació de l'usuari es diu des d'on es compta.
      await tester.pumpWidget(list(fromUser: false));
      expect(find.text('Adreça · a 350 m del centre del mapa'), findsOneWidget);
    });

    testWidgets('does not show the source without results', (tester) async {
      await tester.pumpWidget(
        _wrap(
          PlaceSuggestionsList(
            stops: const [],
            placesAttribution: '© ICGC',
            onCurrentLocation: () {},
            onPickOnMap: () {},
            onStopSelected: (_) {},
          ),
        ),
      );

      expect(find.text('© ICGC'), findsNothing);
    });

    testWidgets('shows progress and errors of the search', (tester) async {
      await tester.pumpWidget(
        _wrap(
          PlaceSuggestionsList(
            stops: const [],
            isSearchingPlaces: true,
            placeSearchError: 'Sense connexió',
            onCurrentLocation: () {},
            onPickOnMap: () {},
            onStopSelected: (_) {},
          ),
        ),
      );

      expect(
        find.byKey(PlaceSuggestionsList.searchingIndicatorKey),
        findsOneWidget,
      );
      expect(find.text('Sense connexió'), findsOneWidget);
    });
  });

  group('PlaceSuggestionsList amb preferits i historial', () {
    final recent = PlannerPlace.address(
      label: 'Plaça Catalunya',
      point: const LatLng(41.387, 2.17),
      description: 'Barcelona',
    );
    final home = PlannerPlace.address(
      label: 'Carrer Aragó 1',
      point: const LatLng(41.39, 2.16),
    );

    Widget list({
      Map<FavouriteSlot, PlannerPlace>? favourites,
      List<PlannerPlace> recents = const [],
      FavouriteSlot? favouriteBeingSet,
      ValueChanged<FavouriteSlot>? onFavouriteSelected,
      ValueChanged<FavouriteSlot>? onFavouriteLongPress,
      ValueChanged<PlannerPlace>? onRecentSelected,
      ValueChanged<PlannerPlace>? onRecentRemoved,
    }) {
      return _wrap(
        PlaceSuggestionsList(
          stops: const [],
          onCurrentLocation: () {},
          onPickOnMap: () {},
          onStopSelected: (_) {},
          favourites: favourites,
          recents: recents,
          favouriteBeingSet: favouriteBeingSet,
          onFavouriteSelected: onFavouriteSelected,
          onFavouriteLongPress: onFavouriteLongPress,
          onRecentSelected: onRecentSelected,
          onRecentRemoved: onRecentRemoved,
        ),
      );
    }

    testWidgets('shows the three favourites, saved or not, then recents', (
      tester,
    ) async {
      await tester.pumpWidget(
        list(favourites: {FavouriteSlot.home: home}, recents: [recent]),
      );

      expect(find.text('Casa'), findsOneWidget);
      expect(find.text('Carrer Aragó 1'), findsOneWidget);
      expect(find.text('Universitat'), findsOneWidget);
      expect(find.text('Feina'), findsOneWidget);
      // Els no desats expliquen com desar-los.
      expect(find.text('Toca per desar-la'), findsNWidgets(2));
      expect(find.text('Plaça Catalunya'), findsOneWidget);

      final favouriteY = tester
          .getTopLeft(
            find.byKey(PlaceSuggestionsList.favouriteKey(FavouriteSlot.work)),
          )
          .dy;
      final recentY = tester
          .getTopLeft(find.byKey(PlaceSuggestionsList.recentKey(recent)))
          .dy;
      expect(favouriteY, lessThan(recentY));
    });

    testWidgets('hides favourites when they are not provided', (tester) async {
      await tester.pumpWidget(list());

      expect(find.text('Casa'), findsNothing);
      expect(find.byIcon(Icons.history), findsNothing);
    });

    testWidgets('tap and long press on a favourite report the slot', (
      tester,
    ) async {
      FavouriteSlot? tapped;
      FavouriteSlot? held;
      await tester.pumpWidget(
        list(
          favourites: {FavouriteSlot.home: home},
          onFavouriteSelected: (slot) => tapped = slot,
          onFavouriteLongPress: (slot) => held = slot,
        ),
      );

      await tester.tap(find.text('Universitat'));
      expect(tapped, FavouriteSlot.university);

      await tester.longPress(find.text('Casa'));
      expect(held, FavouriteSlot.home);

      // Un preferit sense lloc no es pot "canviar".
      held = null;
      await tester.longPress(find.text('Feina'));
      expect(held, isNull);
    });

    testWidgets('selects and removes a recent place', (tester) async {
      PlannerPlace? selected;
      PlannerPlace? removed;
      await tester.pumpWidget(
        list(
          recents: [recent],
          onRecentSelected: (place) => selected = place,
          onRecentRemoved: (place) => removed = place,
        ),
      );

      await tester.tap(find.text('Plaça Catalunya'));
      expect(selected, recent);

      await tester.tap(
        find.byKey(PlaceSuggestionsList.recentRemoveKey(recent)),
      );
      expect(removed, recent);
    });

    testWidgets('shows a hint while a favourite is being set', (tester) async {
      await tester.pumpWidget(
        list(favourites: const {}, favouriteBeingSet: FavouriteSlot.home),
      );

      expect(
        find.descendant(
          of: find.byKey(PlaceSuggestionsList.favouriteHintKey),
          matching: find.text('Tria la ubicació de Casa'),
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('one tap on a suggestion works while a field has the cursor', (
    tester,
  ) async {
    var pick = 0;
    await tester.pumpWidget(
      _wrap(
        Column(
          children: [
            RoutePlannerPanel(
              origin: null,
              destination: null,
              editingField: PlannerField.destination,
              onBack: () {},
              onSwap: () {},
              onStartEditing: (_) {},
              onQueryChanged: (_) {},
            ),
            PlaceSuggestionsList(
              stops: const [],
              onCurrentLocation: () {},
              onPickOnMap: () => pick++,
              onStopSelected: (_) {},
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.byKey(RoutePlannerPanel.destinationFieldKey));
    await tester.pump();

    await tester.tap(find.text('Tria al mapa'));
    await tester.pump();

    expect(pick, 1);
  });

  group('MapPickOverlay', () {
    testWidgets('confirms and cancels the picked point', (tester) async {
      var confirms = 0;
      var cancels = 0;
      await tester.pumpWidget(
        _wrap(
          MapPickOverlay(
            field: PlannerField.origin,
            onConfirm: () => confirms++,
            onCancel: () => cancels++,
          ),
        ),
      );

      expect(
        find.text('Mou el mapa per triar el punt de sortida'),
        findsOneWidget,
      );

      await tester.tap(find.text('Fixa l’origen'));
      await tester.tap(find.text('Cancel·la'));
      expect(confirms, 1);
      expect(cancels, 1);
    });
  });

  group('RouteOptionsSheet', () {
    testWidgets('lists available and unavailable options', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const RouteOptionsSheet(
            isLoading: false,
            options: [
              RouteOption(
                mode: TravelMode.transit,
                unavailableReason: 'Encara no disponible',
              ),
              RouteOption(
                mode: TravelMode.walk,
                duration: Duration(minutes: 12),
                distanceMeters: 950,
                isEstimate: true,
              ),
            ],
          ),
        ),
      );

      expect(find.text('Com hi vols anar?'), findsOneWidget);
      expect(find.text('Transport públic'), findsOneWidget);
      expect(find.text('Encara no disponible'), findsOneWidget);
      expect(find.text('A peu'), findsOneWidget);
      expect(find.text('950 m'), findsOneWidget);
      expect(find.text('≈ 12 min'), findsOneWidget);
      expect(
        find.text('Temps aproximats a partir de la distància.'),
        findsOneWidget,
      );
    });

    testWidgets('shows the time range and distance in the subtitle', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          RouteOptionsSheet(
            isLoading: false,
            options: [
              RouteOption(
                mode: TravelMode.walk,
                duration: const Duration(minutes: 27),
                distanceMeters: 1200,
                isEstimate: true,
                departureTime: DateTime(2026, 1, 1, 8, 15),
                arrivalTime: DateTime(2026, 1, 1, 8, 42),
              ),
            ],
          ),
        ),
      );

      expect(find.text('08:15 — 08:42 · 1,2 km'), findsOneWidget);
      expect(find.text('≈ 27 min'), findsOneWidget);
    });

    testWidgets('shows the duration as a trailing label', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(
          const RouteOptionsSheet(
            isLoading: false,
            options: [
              RouteOption(
                mode: TravelMode.transit,
                unavailableReason: 'Encara no disponible',
              ),
              RouteOption(
                mode: TravelMode.walk,
                duration: Duration(minutes: 27),
                isEstimate: true,
              ),
              RouteOption(
                mode: TravelMode.bike,
                duration: Duration(minutes: 65),
              ),
            ],
          ),
        ),
      );

      expect(find.text('≈ 27 min'), findsOneWidget);
      expect(find.text('1 h 05 min'), findsOneWidget);
      expect(find.textContaining('min'), findsNWidgets(2));
      expect(
        find.bySemanticsLabel('Durada aproximada: 27 min'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Durada: 1 h 05 min'), findsOneWidget);
      handle.dispose();
    });

    test('formats time ranges with padding and across midnight', () {
      expect(
        RouteOptionsSheet.formatTimeRange(
          DateTime(2026, 1, 1, 8, 5),
          DateTime(2026, 1, 1, 9, 2),
        ),
        '08:05 — 09:02',
      );
      expect(
        RouteOptionsSheet.formatTimeRange(
          DateTime(2026, 1, 1, 23, 50),
          DateTime(2026, 1, 2, 0, 10),
        ),
        '23:50 — 00:10',
      );
    });

    testWidgets('the close button calls onClose, also while loading', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var closes = 0;
      await tester.pumpWidget(
        _wrap(
          RouteOptionsSheet(
            options: const [],
            isLoading: true,
            onClose: () => closes++,
          ),
        ),
      );

      final close = find.byTooltip('Tancar');
      expect(
        tester.getSemantics(close),
        isSemantics(isButton: true, tooltip: 'Tancar', hasTapAction: true),
      );
      await tester.tap(close);
      expect(closes, 1);
      handle.dispose();
    });

    testWidgets('without onClose there is no close button', (tester) async {
      await tester.pumpWidget(
        _wrap(const RouteOptionsSheet(options: [], isLoading: false)),
      );

      expect(find.byTooltip('Tancar'), findsNothing);
    });

    testWidgets('shows a spinner while loading', (tester) async {
      await tester.pumpWidget(
        _wrap(const RouteOptionsSheet(options: [], isLoading: true)),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    test('formats durations and distances in Catalan style', () {
      expect(
        RouteOptionsSheet.formatDuration(const Duration(minutes: 12)),
        '12 min',
      );
      expect(
        RouteOptionsSheet.formatDuration(const Duration(minutes: 65)),
        '1 h 05 min',
      );
      expect(RouteOptionsSheet.formatDistance(950), '950 m');
      expect(RouteOptionsSheet.formatDistance(2430), '2,4 km');
    });
  });
}
