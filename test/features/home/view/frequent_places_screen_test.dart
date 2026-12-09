import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:app_mobilicat/features/home/view/frequent_places_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _userLocation = LatLng(41.38000, 2.17000);
const _picked = LatLng(41.40000, 2.19000);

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
