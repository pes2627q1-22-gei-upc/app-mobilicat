import 'package:app_mobilicat/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App smoke test: boots and displays bottom nav items', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});

    await tester.pumpWidget(const MobiliCatApp());
    await tester.pumpAndSettle();

    // Verifica que se renderizan las etiquetas de la barra inferior
    expect(find.text('Rutes'), findsOneWidget);
    expect(find.text('Mapa'), findsOneWidget);
    expect(find.text('Perfil'), findsAtLeastNWidgets(1));
  });
}
