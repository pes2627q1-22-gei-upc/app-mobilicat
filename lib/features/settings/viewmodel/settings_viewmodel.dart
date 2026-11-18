import 'package:app_mobilicat/features/settings/model/user_settings.dart';
import 'package:app_mobilicat/features/settings/services/settings_local_storage.dart';
import 'package:flutter/foundation.dart';

class SettingsViewModel extends ChangeNotifier {
  SettingsViewModel({SettingsLocalStorage? localStorage})
    : _localStorage = localStorage ?? SettingsLocalStorage() {
    unawaited(load());
  }

  final SettingsLocalStorage _localStorage;

  UserSettings _settings = const UserSettings();
  UserSettings get settings => _settings;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  Future<void> load() async {
    _isLoading = true;
    notifyListeners();

    try {
      _settings = await _localStorage.load();
    } on Exception catch (error) {
      debugPrint('Error carregant configuració: $error');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateDarkMode({required bool value}) async {
    _settings = _settings.copyWith(isDarkMode: value);
    notifyListeners();
    await _localStorage.save(_settings);
  }

  Future<void> updateNotifications({required bool value}) async {
    _settings = _settings.copyWith(notificationsEnabled: value);
    notifyListeners();
    await _localStorage.save(_settings);
  }

  Future<void> updateLanguage(String code) async {
    _settings = _settings.copyWith(languageCode: code);
    notifyListeners();
    await _localStorage.save(_settings);
  }
}

// Helper per evitar errors de Future no esperats
void unawaited(Future<void> future) {}
