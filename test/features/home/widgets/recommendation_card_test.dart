import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/home/model/frequent_place.dart';
import 'package:app_mobilicat/features/home/widgets/recommendation_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'recommendation_samples.dart';

/// Targeta de recomanació i opció de Preferències (US #30, #334).
void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    ThemeData? theme,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        home: Scaffold(
          body: Align(alignment: Alignment.bottomCenter, child: child),
        ),
      ),
    );
  }

  RecommendationCard card({
    bool withSuggestion = true,
    Duration leaveIn = const Duration(minutes: 10),
    VoidCallback? onSchedule,
    VoidCallback? onDismiss,
    VoidCallback? onNever,
    VoidCallback? onOpen,
    FrequentPlaceType kind = FrequentPlaceType.work,
  }) => RecommendationCard(
    recommendation: sampleRecommendation(
      withSuggestion: withSuggestion,
      leaveIn: leaveIn,
      kind: kind,
    ),
    onSchedule: onSchedule ?? () {},
    onDismiss: onDismiss ?? () {},
    onNeverSuggest: onNever,
    onOpen: onOpen,
    clock: () => sampleNow,
  );

  testWidgets('mostra títol, compte enrere, línia, parada i motiu', (
    tester,
  ) async {
    await pump(tester, card());

    // L'hora es mostra en hora local, sigui quina sigui la del test.
    final local = sampleNow.add(const Duration(minutes: 18)).toLocal();
    final departureClock =
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';

    expect(find.text('Cap a la feina?'), findsOneWidget);
    expect(find.text('Surt en 10 min'), findsOneWidget);
    expect(find.text('L3'), findsOneWidget);
    expect(find.text('Parada: Plaça Catalunya'), findsOneWidget);
    expect(find.text('El vehicle surt a les $departureClock'), findsOneWidget);
    expect(
      find.text('Ho fas habitualment: Feiners cap a les 08:30 · 12 vegades'),
      findsOneWidget,
    );
    expect(find.text('Programa’l'), findsOneWidget);
    expect(find.text('Ara no'), findsOneWidget);
    expect(find.byIcon(Icons.work_rounded), findsOneWidget);
  });

  testWidgets('«Surt ara» quan ja és hora', (tester) async {
    await pump(tester, card(leaveIn: const Duration(minutes: -1)));
    expect(find.text('Surt ara'), findsOneWidget);
  });

  testWidgets('el xip de la línia té el color de la línia', (tester) async {
    await pump(tester, card());
    final badge = tester.widget<Container>(
      find
          .ancestor(of: find.text('L3'), matching: find.byType(Container))
          .first,
    );
    expect((badge.decoration! as BoxDecoration).color, const Color(0xFF33A02C));
  });

  testWidgets('Programa’l i Ara no avisen', (tester) async {
    var scheduled = 0;
    var dismissed = 0;
    await pump(
      tester,
      card(onSchedule: () => scheduled++, onDismiss: () => dismissed++),
    );

    await tester.tap(find.byKey(RecommendationCard.scheduleKey));
    expect((scheduled, dismissed), (1, 0));
    await tester.tap(find.byKey(RecommendationCard.dismissKey));
    expect((scheduled, dismissed), (1, 1));
  });

  testWidgets('el menú deixa no tornar-ho a suggerir', (tester) async {
    var never = 0;
    await pump(tester, card(onNever: () => never++));

    await tester.tap(find.byKey(RecommendationCard.menuKey));
    await tester.pumpAndSettle();
    expect(find.text('No m’ho tornis a suggerir'), findsOneWidget);
    await tester.tap(find.byKey(RecommendationCard.neverSuggestKey));
    await tester.pumpAndSettle();
    expect(never, 1);
  });

  testWidgets('sense callbacks opcionals no hi ha menú ni es pot tocar', (
    tester,
  ) async {
    await pump(tester, card());
    expect(find.byKey(RecommendationCard.menuKey), findsNothing);
    expect(find.byKey(const Key('recommendation_open')), findsNothing);
  });

  testWidgets('tocar la targeta obre la ruta', (tester) async {
    var opened = 0;
    await pump(tester, card(onOpen: () => opened++));
    await tester.tap(find.text('Surt en 10 min'));
    expect(opened, 1);
  });

  testWidgets('variant compacta sense sortida', (tester) async {
    await pump(tester, card(withSuggestion: false));

    expect(find.text('Cap a la feina?'), findsOneWidget);
    expect(
      find.text('Hi acostumes a anar: Feiners cap a les 08:30'),
      findsOneWidget,
    );
    expect(find.byKey(RecommendationCard.headlineKey), findsNothing);
    expect(find.text('L3'), findsNothing);
    expect(find.text('Programa’l'), findsOneWidget);
    expect(find.text('Ara no'), findsOneWidget);
  });

  testWidgets('el compte enrere s’actualitza amb el temps', (tester) async {
    var now = sampleNow;
    await pump(
      tester,
      RecommendationCard(
        recommendation: sampleRecommendation(),
        onSchedule: () {},
        onDismiss: () {},
        clock: () => now,
      ),
    );
    expect(find.text('Surt en 10 min'), findsOneWidget);

    now = sampleNow.add(const Duration(minutes: 6));
    await tester.pump(const Duration(seconds: 21));
    expect(find.text('Surt en 4 min'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('es pinta en mode ${dark ? 'fosc' : 'clar'}', (tester) async {
      await pump(
        tester,
        card(
          onNever: () {},
          onOpen: () {},
          leaveIn: const Duration(minutes: 3),
        ),
        theme: dark ? AppTheme.dark : AppTheme.light,
      );
      expect(tester.takeException(), isNull);
      final container = tester.widget<Container>(
        find
            .ancestor(
              of: find.text('Cap a la feina?'),
              matching: find.byType(Container),
            )
            .last,
      );
      expect(
        (container.decoration! as BoxDecoration).color,
        dark ? AppTheme.darkSurface : AppTheme.surface,
      );
      final headline = tester.widget<Text>(
        find.byKey(RecommendationCard.headlineKey),
      );
      // Ambre quan queda poc.
      expect(
        headline.style!.color,
        dark ? Colors.amber.shade300 : Colors.orange.shade800,
      );
    });
  }

  testWidgets('cap a casa i cap a un lloc qualsevol', (tester) async {
    await pump(tester, card(kind: FrequentPlaceType.home));
    expect(find.text('Cap a casa?'), findsOneWidget);
    expect(find.byIcon(Icons.home_rounded), findsOneWidget);
  });

  group('RecommendationsSettingTile', () {
    testWidgets('mostra el text i canvia', (tester) async {
      var value = false;
      await pump(
        tester,
        StatefulBuilder(
          builder: (context, setState) => RecommendationsSettingTile(
            value: value,
            onChanged: (next) => setState(() => value = next),
          ),
        ),
      );

      expect(find.text('Recomanacions de trajectes'), findsOneWidget);
      expect(
        find.text(
          'Fem servir els trajectes que busques i fas per suggerir-te’n',
        ),
        findsOneWidget,
      );
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

      await tester.tap(find.byType(SwitchListTile));
      await tester.pump();
      expect(value, isTrue);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    });

    testWidgets('sense callback queda desactivada', (tester) async {
      await pump(
        tester,
        const RecommendationsSettingTile(value: true, onChanged: null),
        theme: AppTheme.dark,
      );
      expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    });
  });
}
