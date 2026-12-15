import 'package:app_mobilicat/features/profile/model/user_reputation.dart';
import 'package:app_mobilicat/features/profile/widgets/reputation_levels_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    UserReputation reputation, {
    bool own = true,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReputationLevelsSheet(reputation: reputation, own: own),
        ),
      ),
    );
  }

  double painted(WidgetTester tester) => tester
      .widget<FractionallySizedBox>(
        find.byKey(ReputationLevelsSheet.progressKey),
      )
      .widthFactor!;

  test('la línia avança un tram per nivell', () {
    double of(int points) =>
        ReputationLevelsSheet.progressOf(UserReputation(points: points));
    expect(of(0), 0);
    expect(of(10), closeTo(1 / 3, 1e-9));
    expect(of(30), closeTo(0.5, 1e-9));
    expect(of(150), 1);
    expect(of(400), 1);
  });

  testWidgets('mostra tots els nivells i el progrés propi', (tester) async {
    await pump(tester, const UserReputation(points: 30));

    expect(find.text('Nivells de reputació'), findsOneWidget);
    expect(find.text('30 punts'), findsOneWidget);
    for (final level in ReputationLevel.values) {
      expect(find.text(level.label), findsOneWidget);
      expect(find.text('${level.minPoints} punts'), findsOneWidget);
    }
    expect(find.text('20 punts per arribar a Fiable'), findsOneWidget);
    expect(painted(tester), closeTo(0.5, 1e-9));
  });

  testWidgets('d’un altre usuari en parla en tercera persona', (tester) async {
    await pump(tester, const UserReputation(points: 12), own: false);
    expect(
      find.text('Li falten 38 punts per arribar a Fiable'),
      findsOneWidget,
    );

    await pump(tester, const UserReputation(points: 200), own: false);
    expect(find.text('Ha arribat al nivell màxim.'), findsOneWidget);
    expect(painted(tester), 1);
  });
}
