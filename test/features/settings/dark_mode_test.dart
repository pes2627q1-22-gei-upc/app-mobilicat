import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/theme/app_theme.dart';
import 'package:app_mobilicat/features/settings/services/settings_local_storage.dart';
import 'package:app_mobilicat/features/settings/view/settings_screen.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// L'app amb el tema del [viewModel], com a main.dart.
Widget _app(SettingsViewModel viewModel, Widget home) => ListenableBuilder(
  listenable: viewModel,
  builder: (context, _) => MaterialApp(
    themeMode: viewModel.themeMode,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    home: home,
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('el mapa fosc fa servir les teselles fosques amb la clau', () {
    final dark = Env.cartoTilesUrl(dark: true);
    expect(dark, contains('dark_nolabels'));
    expect(dark, contains('key=${Env.cartoApiKey}'));
    expect(Env.cartoTilesUrl(dark: false), Env.cartoNoLabelsUrl);
  });

  testWidgets('per defecte l’app és en mode clar, encara que el sistema sigui '
      'fosc', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    final viewModel = SettingsViewModel(localStorage: SettingsLocalStorage());
    await viewModel.load();
    expect(viewModel.settings.isDarkMode, isFalse);
    expect(viewModel.themeMode, ThemeMode.light);

    late BuildContext context;
    await tester.pumpWidget(
      _app(
        viewModel,
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(AppTheme.isDark(context), isFalse);
  });

  testWidgets('l’interruptor de Mode fosc canvia el tema i es desa', (
    tester,
  ) async {
    final viewModel = SettingsViewModel(localStorage: SettingsLocalStorage());
    late BuildContext screenContext;

    await tester.pumpWidget(
      _app(
        viewModel,
        Builder(
          builder: (context) {
            screenContext = context;
            return SettingsScreen(viewModel: viewModel);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(AppTheme.isDark(screenContext), isFalse);
    expect(AppTheme.surfaceOf(screenContext), AppTheme.surface);

    await tester.tap(find.text('Mode fosc'));
    await tester.pumpAndSettle();

    expect(viewModel.settings.isDarkMode, isTrue);
    expect(AppTheme.isDark(screenContext), isTrue);
    expect(AppTheme.surfaceOf(screenContext), AppTheme.darkSurface);
    expect(AppTheme.textPrimaryOf(screenContext), AppTheme.darkTextPrimary);

    // Es manté en tornar a obrir l'app.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('settings_dark_mode'), isTrue);
    final reopened = SettingsViewModel(localStorage: SettingsLocalStorage());
    await reopened.load();
    expect(reopened.themeMode, ThemeMode.dark);
  });

  testWidgets('en mode clar els colors adaptables són els de sempre', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );

    expect(AppTheme.surfaceOf(context), AppTheme.surface);
    expect(AppTheme.backgroundOf(context), AppTheme.backgroundLight);
    expect(AppTheme.borderOf(context), AppTheme.borderLight);
    expect(AppTheme.textPrimaryOf(context), AppTheme.textPrimary);
    expect(AppTheme.textSecondaryOf(context), AppTheme.textSecondary);
    expect(AppTheme.primaryOf(context), AppTheme.primaryDark);
    expect(
      AppTheme.navyOf(context, const Color(0xFF2B3A67)),
      const Color(0xFF2B3A67),
    );
  });
}
