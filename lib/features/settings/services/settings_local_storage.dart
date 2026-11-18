import 'package:app_mobilicat/features/settings/model/user_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsLocalStorage {
  static const String _kDarkMode = 'settings_dark_mode';
  static const String _kNotifications = 'settings_notifications';
  static const String _kLanguage = 'settings_language';

  Future<UserSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return UserSettings(
      isDarkMode: prefs.getBool(_kDarkMode) ?? false,
      notificationsEnabled: prefs.getBool(_kNotifications) ?? true,
      languageCode: prefs.getString(_kLanguage) ?? 'ca',
    );
  }

  Future<void> save(UserSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kDarkMode, settings.isDarkMode);
    await prefs.setBool(_kNotifications, settings.notificationsEnabled);
    await prefs.setString(_kLanguage, settings.languageCode);
  }
}
