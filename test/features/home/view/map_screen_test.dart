import 'package:app_mobilicat/features/home/view/map_screen.dart';
import 'package:app_mobilicat/features/home/widgets/search_bar_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('geolocalització: baix a l’esquerra i amagada al planificador', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: MapScreen()));
    await tester.pump();

    final button = find.byTooltip('Centra el mapa a la meva ubicació');
    expect(button, findsOneWidget);
    final rect = tester.getRect(button);
    expect(rect.left, 16);
    expect(rect.bottom, tester.getSize(find.byType(MapScreen)).height - 16);

    await tester.tap(find.byType(SearchBarWidget));
    await tester.pump();
    await tester.pump();
    expect(button, findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
