import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/settings/services/preferences_api_service.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Manté igual al dispositiu i al compte si l'usuari vol recomanacions (#337):
/// amb l'opció desactivada, el backend no desa els seus trajectes.
///
/// - En canviar l'opció amb sessió, s'envia al compte. Si falla, es torna a
///   provar en el pròxim canvi o en obrir l'app.
/// - En obrir l'app o iniciar sessió, mana el compte, si no és que al
///   dispositiu hi ha un canvi per enviar.
class RecommendationsSyncService {
  RecommendationsSyncService({
    PreferencesApiService? preferences,
    SessionService? session,
    SettingsViewModel? settings,
  }) : _session = session ?? SessionService.instance,
       _settings = settings ?? SettingsViewModel.instance,
       _preferences = preferences ?? PreferencesApiService(session: session);

  static final RecommendationsSyncService instance =
      RecommendationsSyncService();

  /// L'últim valor que se sap que té un compte, i de quin compte és.
  static const String accountKey = 'settings_recommendations.account';
  static const String valueKey = 'settings_recommendations.account_value';

  final PreferencesApiService _preferences;
  final SessionService _session;
  final SettingsViewModel _settings;

  Future<void> _queue = Future.value();
  bool _started = false;

  /// El que el compte té en aquesta sessió; null si encara no se sap.
  bool? _synced;

  bool get _enabled => _settings.settings.recommendationsEnabled;

  /// Es crida una vegada en obrir l'app, amb la sessió ja recuperada.
  Future<void> init() async {
    if (_started) return;
    _started = true;
    _session.addListener(_onSessionChanged);
    _settings.addListener(_onSettingsChanged);
    await _sync();
  }

  void _onSessionChanged() {
    _synced = null;
    unawaited(_sync());
  }

  void _onSettingsChanged() => unawaited(_sync());

  /// D'una en una, perquè al compte hi quedi l'últim canvi.
  Future<void> _sync() {
    return _queue = _queue.then((_) async {
      final userId = _session.userId;
      if (_settings.isLoading || !_session.isSignedIn || userId == null) return;
      if (_synced == _enabled) return;
      try {
        final enabled = _enabled;
        if (_synced != null || await _hasChange(userId)) {
          await _preferences.updateRecommendations(enabled: enabled);
          await _remember(userId, enabled: enabled);
          return;
        }
        final account = await _preferences.fetchRecommendationsEnabled();
        // Null: el backend no en diu res. I si l'usuari l'ha canviat mentre
        // s'esperava, el seu canvi ja és a la cua.
        if (account == null || _session.userId != userId) return;
        await _remember(userId, enabled: account);
        if (_enabled == enabled && account != enabled) {
          await _settings.updateRecommendations(
            recommendationsEnabled: account,
          );
        }
      } on Object catch (error) {
        debugPrint('No s’han pogut sincronitzar les recomanacions: $error');
      }
    });
  }

  /// Si el dispositiu té un valor que el compte [userId] encara no té. El que
  /// era d'un altre compte no hi passa.
  Future<bool> _hasChange(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final owner = prefs.getString(accountKey);
    if (owner == null) return !_enabled;
    return owner == userId && prefs.getBool(valueKey) != _enabled;
  }

  Future<void> _remember(String userId, {required bool enabled}) async {
    if (_session.userId == userId) _synced = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(accountKey, userId);
    await prefs.setBool(valueKey, enabled);
  }

  void dispose() {
    _session.removeListener(_onSessionChanged);
    _settings.removeListener(_onSettingsChanged);
  }
}
