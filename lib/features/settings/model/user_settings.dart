class UserSettings {
  const UserSettings({
    this.isDarkMode = false,
    this.notificationsEnabled = true,
    this.languageCode = 'ca', // 'ca' per defecte (català)
  });

  final bool isDarkMode;
  final bool notificationsEnabled;
  final String languageCode;

  UserSettings copyWith({
    bool? isDarkMode,
    bool? notificationsEnabled,
    String? languageCode,
  }) {
    return UserSettings(
      isDarkMode: isDarkMode ?? this.isDarkMode,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      languageCode: languageCode ?? this.languageCode,
    );
  }
}
