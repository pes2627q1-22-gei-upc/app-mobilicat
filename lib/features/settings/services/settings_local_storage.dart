import 'package:app_mobilicat/features/settings/model/user_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsLocalStorage {
  static const String _kDarkMode = 'settings_dark_mode';
  static const String _kNotifications = 'settings_notifications';
  // Només local: el backend (PATCH /me/preferences) encara no té aquest camp.
  // Es podrà sincronitzar quan l'afegeixi.
  static const String _kRecommendations = 'settings_recommendations';
  static const String _kLanguage = 'settings_language';

  Future<UserSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return UserSettings(
      isDarkMode: prefs.getBool(_kDarkMode) ?? false,
      notificationsEnabled: prefs.getBool(_kNotifications) ?? true,
      recommendationsEnabled: prefs.getBool(_kRecommendations) ?? true,
      languageCode: prefs.getString(_kLanguage) ?? 'ca',
    );
  }

  Future<void> save(UserSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kDarkMode, settings.isDarkMode);
    await prefs.setBool(_kNotifications, settings.notificationsEnabled);
    await prefs.setBool(_kRecommendations, settings.recommendationsEnabled);
    await prefs.setString(_kLanguage, settings.languageCode);
  }
}
