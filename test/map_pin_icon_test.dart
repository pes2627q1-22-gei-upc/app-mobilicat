import 'package:app_mobilicat/app.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<({Color pin, Color outline})> pumpIcon(
    WidgetTester tester, {
    required bool isSelected,
    ThemeData? theme,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        home: Center(child: MapPinIcon(isSelected: isSelected)),
      ),
    );
    Color colorOf(Key key) => tester.widget<Icon>(find.byKey(key)).color!;
    return (
      pin: colorOf(MapPinIcon.pinKey),
      outline: colorOf(MapPinIcon.outlineKey),
    );
  }

  group('icona del mapa de la barra inferior', () {
    testWidgets('sense seleccionar, el pin es distingeix del mapa blau', (
      tester,
    ) async {
      final colors = await pumpIcon(tester, isSelected: false);

      expect(colors.pin, Colors.white);
      expect(colors.pin, isNot(AppTheme.navBarContent));
      // El contorn és del color de la barra i retalla el pin del mapa.
      expect(colors.outline, AppTheme.navBarAmber);
    });

    testWidgets('seleccionada, pin taronja amb contorn del quadre', (
      tester,
    ) async {
      final colors = await pumpIcon(tester, isSelected: true);

      expect(colors.pin, AppTheme.accentOrange);
      expect(colors.outline, AppTheme.primaryDark);
    });

    testWidgets('en mode fosc el pin no es confon amb el mapa blanc', (
      tester,
    ) async {
      final colors = await pumpIcon(
        tester,
        isSelected: false,
        theme: AppTheme.dark,
      );

      expect(colors.pin, AppTheme.accentOrange);
      expect(colors.outline, AppTheme.navBarBlue);
    });
  });
}
