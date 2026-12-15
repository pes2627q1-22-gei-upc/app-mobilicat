import 'package:app_mobilicat/features/profile/model/user_reputation.dart';
import 'package:app_mobilicat/features/profile/widgets/reputation_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester tester, UserReputation reputation) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ReputationCard(reputation: reputation)),
      ),
    );
  }

  testWidgets('mostra nivell, punts, progrés i resum', (tester) async {
    await pump(
      tester,
      const UserReputation(
        points: 30,
        incidentsPublished: 6,
        usefulVotesReceived: 31,
      ),
    );

    expect(find.text('Col·laborador'), findsOneWidget);
    expect(find.text('30 punts'), findsOneWidget);
    expect(find.text('20 punts per arribar a Fiable'), findsOneWidget);
    expect(
      find.text('6 incidències publicades · 31 valoracions útils rebudes'),
      findsOneWidget,
    );
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 0.5);
  });

  for (final (count, text) in [
    (
      0,
      'També guanyes punts quan algú altre confirma una arribada que has '
          'reportat.',
    ),
    (1, '1 report d’arribada validat'),
    (4, '4 reports d’arribada validats'),
  ]) {
    testWidgets('reports d’arribada validats: $count', (tester) async {
      await pump(
        tester,
        UserReputation(points: 12, arrivalReportsValidated: count),
      );
      expect(find.text(text), findsOneWidget);
    });
  }

  testWidgets('tocant-la mostra tots els nivells', (tester) async {
    await pump(tester, const UserReputation(points: 30));

    await tester.tap(find.byType(ReputationCard));
    await tester.pumpAndSettle();

    expect(find.text('Nivells de reputació'), findsOneWidget);
    expect(find.text('Referent'), findsOneWidget);
    expect(find.text('150 punts'), findsOneWidget);
  });

  testWidgets('al nivell màxim ho celebra', (tester) async {
    await pump(tester, const UserReputation(points: 200));

    expect(find.text('Referent'), findsOneWidget);
    expect(find.text('Has arribat al nivell màxim!'), findsOneWidget);
  });
}
