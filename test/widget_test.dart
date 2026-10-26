import 'package:app_mobilicat/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App smoke test: boots and displays bottom nav items', (
    tester,
  ) async {
    await tester.pumpWidget(const MobiliCatApp());
    await tester.pumpAndSettle();

    // Verify that bottom navigation bar labels are rendered (in Catalan)
    expect(find.text('Rutes'), findsOneWidget);
    expect(find.text('Mapa'), findsOneWidget);
    expect(find.text('Incidents'), findsOneWidget);
  });
}
