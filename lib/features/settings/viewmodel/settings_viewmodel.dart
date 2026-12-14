import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/settings/model/user_settings.dart';
import 'package:app_mobilicat/features/settings/services/settings_local_storage.dart';
import 'package:flutter/material.dart';

class SettingsViewModel extends ChangeNotifier {
  SettingsViewModel({SettingsLocalStorage? localStorage})
    : _localStorage = localStorage ?? SettingsLocalStorage() {
    unawaited(load());
  }

  /// Instància global compartida per tota l'app (main.dart i SettingsScreen).
  static final SettingsViewModel instance = SettingsViewModel();

  final SettingsLocalStorage _localStorage;

  UserSettings _settings = const UserSettings();
  UserSettings get settings => _settings;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  ThemeMode get themeMode =>
      _settings.isDarkMode ? ThemeMode.dark : ThemeMode.light;

  Locale get locale => Locale(_settings.languageCode);

  Future<void> load() async {
    _isLoading = true;
    notifyListeners();

    try {
      _settings = await _localStorage.load();
      AppLanguage.set(_settings.languageCode);
    } on Object catch (error) {
      debugPrint('Error carregant configuració: $error');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateDarkMode({required bool isDarkMode}) async {
    _settings = _settings.copyWith(isDarkMode: isDarkMode);
    notifyListeners();
    await _localStorage.save(_settings);
  }

  Future<void> updateNotifications({required bool notificationsEnabled}) async {
    _settings = _settings.copyWith(notificationsEnabled: notificationsEnabled);
    notifyListeners();
    await _localStorage.save(_settings);
  }

  Future<void> updateRecommendations({
    required bool recommendationsEnabled,
  }) async {
    _settings = _settings.copyWith(
      recommendationsEnabled: recommendationsEnabled,
    );
    notifyListeners();
    await _localStorage.save(_settings);
  }

  Future<void> updateLanguage(String code) async {
    _settings = _settings.copyWith(languageCode: code);
    // Tota l'app es torna a pintar en el nou idioma.
    AppLanguage.set(code);
    notifyListeners();
    await _localStorage.save(_settings);
  }
}
