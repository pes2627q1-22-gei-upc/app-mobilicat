import 'dart:async';

import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:app_mobilicat/features/home/model/planner_place.dart';
import 'package:app_mobilicat/features/home/services/geocoder_service.dart';
import 'package:app_mobilicat/features/home/view/frequent_places_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _userLocation = LatLng(41.38000, 2.17000);
const _picked = LatLng(41.40000, 2.19000);

/// Geocodificador fals: cada cerca espera que el test hi respongui.
class _FakeGeocoder implements GeocoderService {
  final searches = <(String, LatLng?, Completer<PlaceSearchResult>)>[];

  @override
  Future<PlaceSearchResult> autocomplete(String text, {LatLng? near}) {
    final completer = Completer<PlaceSearchResult>();
    searches.add((text, near, completer));
    return completer.future;
  }

  @override
  void dispose() {}
}

Finder get _pickOnMap => find.text('Escollir el punt al mapa');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<List<FrequentPlaceDraft>> pumpScreen(
    WidgetTester tester, {
    FrequentPlaceDraft? pendingDraft,
  }) async {
    final drafts = <FrequentPlaceDraft>[];
    await tester.pumpWidget(
      MaterialApp(
        home: FrequentPlacesScreen(
          initialLocation: _userLocation,
          onPickLocation: drafts.add,
          pendingDraft: pendingDraft,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return drafts;
  }

  group('triar el punt d’un lloc freqüent al mapa', () {
    testWidgets('anar al mapa s’emporta el formulari tal com està', (
      tester,
    ) async {
      final drafts = await pumpScreen(tester);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Gimnàs');
      await tester.tap(_pickOnMap);
      await tester.pumpAndSettle();

      expect(drafts.single.label, 'Gimnàs');
      expect(drafts.single.location, _userLocation);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('en tornar, el formulari es reobre amb el punt nou', (
      tester,
    ) async {
      const draft = FrequentPlaceDraft(
        type: FrequentPlaceType.work,
        label: 'Oficina',
        address: 'Carrer Antic, 1',
        location: _userLocation,
      );
      await pumpScreen(tester, pendingDraft: draft.withPickedLocation(_picked));

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Oficina'), findsOneWidget);
      // El punt nou substitueix l'anterior i l'adreça que hi anava.
      expect(find.text('Punt seleccionat: 41.40000, 2.19000'), findsOneWidget);
      expect(find.text('Carrer Antic, 1'), findsNothing);
    });

    testWidgets('el punt triat no queda per al lloc següent', (tester) async {
      await pumpScreen(
        tester,
        pendingDraft: const FrequentPlaceDraft().withPickedLocation(_picked),
      );

      await tester.tap(find.text('Cancel·lar'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      expect(find.text('Punt seleccionat: 41.40000, 2.19000'), findsNothing);
      expect(find.text('Punt seleccionat: 41.38000, 2.17000'), findsOneWidget);
    });

    testWidgets('el botó de la barra va al mapa sense formulari', (
      tester,
    ) async {
      final drafts = await pumpScreen(tester);

      await tester.tap(find.byTooltip('Escollir punt al mapa'));
      await tester.pumpAndSettle();

      expect(drafts.single.isEmpty, isTrue);
    });
  });

  group('cercar l’adreça d’un lloc freqüent', () {
    const mapCenter = LatLng(41.98000, 2.82000);
    final found = PlannerPlace.address(
      label: 'Carrer Major 10, Girona',
      point: const LatLng(41.98500, 2.82500),
      description: 'Adreça',
      distanceMeters: 700,
    );

    Future<_FakeGeocoder> search(
      WidgetTester tester,
      String text, {
      LatLng? userLocation,
    }) async {
      final geocoder = _FakeGeocoder();
      await tester.pumpWidget(
        MaterialApp(
          home: FrequentPlacesScreen(
            initialLocation: userLocation,
            mapCenter: mapCenter,
            geocoder: geocoder,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, text);
      await tester.tap(find.text('Cercar adreça'));
      await tester.pump();
      return geocoder;
    }

    testWidgets('mostra el detall i la font, i en tria un', (tester) async {
      final geocoder = await search(
        tester,
        'major 10',
        userLocation: _userLocation,
      );
      final (text, near, answer) = geocoder.searches.single;
      expect(text, 'major 10');
      expect(near, _userLocation);

      answer.complete(PlaceSearchResult([found], attribution: '© ICGC'));
      await tester.pumpAndSettle();

      expect(find.text('Adreça · a 700 m'), findsOneWidget);
      expect(find.text('© ICGC'), findsOneWidget);

      await tester.ensureVisible(find.text('Carrer Major 10, Girona'));
      await tester.tap(find.text('Carrer Major 10, Girona'));
      await tester.pumpAndSettle();

      expect(find.text('Punt seleccionat: 41.98500, 2.82500'), findsOneWidget);
      expect(find.text('© ICGC'), findsNothing);
    });

    testWidgets('sense la ubicació, cerca a prop del centre del mapa', (
      tester,
    ) async {
      final geocoder = await search(tester, 'major 10');
      final (_, near, answer) = geocoder.searches.single;
      expect(near, mapCenter);

      answer.complete(PlaceSearchResult([found]));
      await tester.pumpAndSettle();

      expect(find.text('Adreça · a 700 m del centre del mapa'), findsOneWidget);
    });

    testWidgets('ignora la resposta si el text ha canviat', (tester) async {
      final geocoder = await search(tester, 'major 10');

      await tester.enterText(find.byType(TextField).last, 'major 12');
      geocoder.searches.single.$3.complete(PlaceSearchResult([found]));
      await tester.pumpAndSettle();

      expect(find.text('Carrer Major 10, Girona'), findsNothing);
      // Es pot tornar a cercar de seguida.
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.tap(find.text('Cercar adreça'));
      await tester.pump();
      expect(geocoder.searches, hasLength(2));
    });
  });

  test('withPickedLocation canvia el punt i treu l’adreça', () {
    const draft = FrequentPlaceDraft(
      label: 'Casa',
      address: 'Carrer Antic, 1',
      location: _userLocation,
    );

    final picked = draft.withPickedLocation(_picked);

    expect(picked.location, _picked);
    expect(picked.address, isNull);
    expect(picked.label, 'Casa');
    expect(const FrequentPlaceDraft().isEmpty, isTrue);
    expect(picked.isEmpty, isFalse);
  });
}
