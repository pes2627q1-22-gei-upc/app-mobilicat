class UserSettings {
  const UserSettings({
    this.isDarkMode = false,
    this.notificationsEnabled = true,
    this.recommendationsEnabled = true,
    this.languageCode = 'ca', // 'ca' per defecte (català)
  });

  final bool isDarkMode;
  final bool notificationsEnabled;
  final bool recommendationsEnabled;
  final String languageCode;

  UserSettings copyWith({
    bool? isDarkMode,
    bool? notificationsEnabled,
    bool? recommendationsEnabled,
    String? languageCode,
  }) {
    return UserSettings(
      isDarkMode: isDarkMode ?? this.isDarkMode,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      recommendationsEnabled:
          recommendationsEnabled ?? this.recommendationsEnabled,
      languageCode: languageCode ?? this.languageCode,
    );
  }
}
