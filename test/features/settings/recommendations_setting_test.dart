import 'package:app_mobilicat/features/settings/model/user_settings.dart';
import 'package:app_mobilicat/features/settings/services/settings_local_storage.dart';
import 'package:app_mobilicat/features/settings/view/settings_screen.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('les recomanacions estan activades per defecte', () async {
    expect(const UserSettings().recommendationsEnabled, isTrue);
    final loaded = await SettingsLocalStorage().load();
    expect(loaded.recommendationsEnabled, isTrue);
  });

  test('es desa i es recupera, i avisa els oients', () async {
    final viewModel = SettingsViewModel(localStorage: SettingsLocalStorage());
    await viewModel.load();
    // El constructor també carrega; deixem que acabi abans de canviar res.
    await Future<void>.delayed(const Duration(milliseconds: 10));
    var notified = 0;
    viewModel.addListener(() => notified++);

    await viewModel.updateRecommendations(recommendationsEnabled: false);
    expect(viewModel.settings.recommendationsEnabled, isFalse);
    expect(notified, greaterThan(0));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('settings_recommendations'), isFalse);
    final reopened = await SettingsLocalStorage().load();
    expect(reopened.recommendationsEnabled, isFalse);
    // No toca la resta d'opcions.
    expect(reopened.notificationsEnabled, isTrue);
  });

  testWidgets('l’interruptor de Recomanacions de trajectes canvia i es desa', (
    tester,
  ) async {
    final viewModel = SettingsViewModel(localStorage: SettingsLocalStorage());
    await tester.pumpWidget(
      MaterialApp(home: SettingsScreen(viewModel: viewModel)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Recomanacions de trajectes'), findsOneWidget);
    expect(viewModel.settings.recommendationsEnabled, isTrue);

    await tester.tap(find.text('Recomanacions de trajectes'));
    await tester.pumpAndSettle();
    expect(viewModel.settings.recommendationsEnabled, isFalse);
    expect(
      (await SharedPreferences.getInstance()).getBool(
        'settings_recommendations',
      ),
      isFalse,
    );

    await tester.tap(find.text('Recomanacions de trajectes'));
    await tester.pumpAndSettle();
    expect(viewModel.settings.recommendationsEnabled, isTrue);
  });
}
