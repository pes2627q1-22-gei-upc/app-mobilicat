import 'dart:io';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/l10n/translations_en.dart';
import 'package:app_mobilicat/core/l10n/translations_es.dart';
import 'package:app_mobilicat/features/settings/services/settings_local_storage.dart';
import 'package:app_mobilicat/features/settings/view/settings_screen.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Totes les claus `tr('...')` del codi (ajuntant literals adjacents).
Set<String> _keysInCode() {
  final literal = RegExp(r"'((?:[^'\\]|\\.)*)'");
  final call = RegExp(r"\btr\(\s*((?:'(?:[^'\\]|\\.)*'\s*)+)");
  final keys = <String>{};
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    if (entity.path.replaceAll(r'\', '/').contains('lib/core/l10n/')) continue;
    final source = entity.readAsStringSync();
    for (final match in call.allMatches(source)) {
      final parts = literal.allMatches(match.group(1)!).map((m) => m.group(1)!);
      // Els literals del codi poden dur escapaments (\$, \').
      keys.add(parts.join().replaceAll(r'\$', r'$').replaceAll(r"\'", "'"));
    }
  }
  return keys;
}

void main() {
  tearDown(() => AppLanguage.setForTesting('ca'));

  group('tr', () {
    test('en català retorna el mateix text', () {
      expect(tr('Mapa'), 'Mapa');
      expect(tr('Capacitat: {0}', [12]), 'Capacitat: 12');
    });

    test('tradueix al castellà i a l’anglès, amb els valors', () {
      AppLanguage.setForTesting('es');
      expect(tr('Transport públic'), 'Transporte público');
      expect(tr('{0} transbords', [2]), '2 transbordos');

      AppLanguage.setForTesting('en');
      expect(tr('Transport públic'), 'Public transport');
      expect(
        tr('Punt al mapa ({0}, {1})', [41.38, 2.17]),
        'Point on the map (41.38, 2.17)',
      );
    });

    test('un text sense traducció es mostra en català', () {
      AppLanguage.setForTesting('en');
      expect(tr('Text que no existeix'), 'Text que no existeix');
    });
  });

  test('tots els textos de l’app tenen traducció al castellà i a l’anglès', () {
    final keys = _keysInCode();
    expect(keys.length, greaterThan(300));

    final missingEs = keys.where((key) => !translationsEs.containsKey(key));
    final missingEn = keys.where((key) => !translationsEn.containsKey(key));
    expect(missingEs, isEmpty, reason: 'Falten al castellà');
    expect(missingEn, isEmpty, reason: 'Falten a l’anglès');
  });

  testWidgets(
    'canviar l’idioma a Preferències tradueix la pantalla al moment',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final viewModel = SettingsViewModel(localStorage: SettingsLocalStorage());
      await tester.pumpWidget(
        MaterialApp(home: SettingsScreen(viewModel: viewModel)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mode fosc'), findsOneWidget);

      await viewModel.updateLanguage('en');
      await tester.pumpAndSettle();

      expect(find.text('Dark mode'), findsOneWidget);
      expect(find.text('Settings & accessibility'), findsOneWidget);
      expect(AppLanguage.code, 'en');

      await viewModel.updateLanguage('es');
      await tester.pumpAndSettle();

      expect(find.text('Modo oscuro'), findsOneWidget);

      // Es desa: en tornar a obrir l'app continua en castellà.
      AppLanguage.setForTesting('ca');
      final reopened = SettingsViewModel(localStorage: SettingsLocalStorage());
      await reopened.load();
      expect(AppLanguage.code, 'es');
    },
  );
}
