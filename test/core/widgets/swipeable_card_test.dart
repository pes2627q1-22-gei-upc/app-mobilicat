import 'package:app_mobilicat/core/widgets/swipeable_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester, Widget card) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [Positioned(left: 0, right: 0, bottom: 0, child: card)],
        ),
      ),
    ),
  );
}

const _content = SizedBox(height: 300, child: Text('Targeta'));

double _top(WidgetTester tester) => tester.getTopLeft(find.text('Targeta')).dy;

void main() {
  testWidgets('arrossegar-la cap avall la tanca', (tester) async {
    var dismissed = 0;
    await _pump(
      tester,
      SwipeableCard(onDismissed: () => dismissed++, child: _content),
    );

    await tester.drag(find.text('Targeta'), const Offset(0, 200));
    await tester.pumpAndSettle();

    expect(dismissed, 1);
  });

  testWidgets('si s’arrossega poc, torna al seu lloc', (tester) async {
    var dismissed = 0;
    await _pump(
      tester,
      SwipeableCard(onDismissed: () => dismissed++, child: _content),
    );
    final start = _top(tester);

    await tester.timedDrag(
      find.text('Targeta'),
      const Offset(0, 40),
      const Duration(milliseconds: 500),
    );
    await tester.pumpAndSettle();

    expect(dismissed, 0);
    expect(_top(tester), start);
  });

  testWidgets('plegable: queda baixada i tocant-la es torna a obrir', (
    tester,
  ) async {
    await _pump(
      tester,
      const SwipeableCard(collapsedHeight: 60, child: _content),
    );
    final start = _top(tester);

    await tester.drag(find.text('Targeta'), const Offset(0, 250));
    await tester.pumpAndSettle();
    // Plegada: només en queden 60 px a la vista.
    expect(_top(tester), closeTo(start + 240, 1));

    await tester.tapAt(
      tester.getTopLeft(find.text('Targeta')) + const Offset(5, 5),
    );
    await tester.pumpAndSettle();
    expect(_top(tester), start);
  });
}
