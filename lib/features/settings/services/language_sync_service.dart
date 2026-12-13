import 'dart:async';

import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/settings/services/preferences_api_service.dart';
import 'package:app_mobilicat/features/settings/viewmodel/settings_viewmodel.dart';
import 'package:flutter/foundation.dart';

/// Envia l'idioma de l'app al backend, que hi escriu les notificacions push.
///
/// - S'envia en obrir l'app amb sessió, en iniciar-ne una i en canviar
///   l'idioma a Preferències.
/// - Mana l'idioma del dispositiu: el backend en desa un per compte, i amb
///   dos dispositius hi queda l'últim enviat.
class LanguageSyncService {
  LanguageSyncService({
    PreferencesApiService? preferences,
    SessionService? session,
    SettingsViewModel? settings,
  }) : _session = session ?? SessionService.instance,
       _settings = settings ?? SettingsViewModel.instance,
       _preferences = preferences ?? PreferencesApiService(session: session);

  static final LanguageSyncService instance = LanguageSyncService();

  final PreferencesApiService _preferences;
  final SessionService _session;
  final SettingsViewModel _settings;

  Future<void> _queue = Future.value();
  bool _started = false;

  /// Idioma que el backend ja té en aquesta sessió, per no repetir-ho.
  String? _sent;

  /// Es crida una vegada en obrir l'app, amb la sessió ja recuperada.
  Future<void> init() async {
    if (_started) return;
    _started = true;
    _session.addListener(_onSessionChanged);
    _settings.addListener(_onSettingsChanged);
    await _sync();
  }

  void _onSessionChanged() {
    // Pot ser un altre compte, o el mateix després de canviar l'idioma en un
    // altre dispositiu.
    _sent = null;
    unawaited(_sync());
  }

  void _onSettingsChanged() => unawaited(_sync());

  /// Les crides van d'una en una perquè al backend hi quedi l'últim idioma.
  /// Si falla, es torna a provar en el pròxim canvi o en obrir l'app.
  Future<void> _sync() {
    return _queue = _queue.then((_) async {
      // Mentre es llegeixen les preferències, l'idioma encara no és el triat.
      if (_settings.isLoading || !_session.isSignedIn) return;
      final code = _settings.settings.languageCode;
      if (code == _sent) return;
      final userId = _session.userId;
      try {
        await _preferences.updateLanguage(code);
        // Si mentrestant ha canviat el compte, el nou encara no el té.
        if (_session.isSignedIn && _session.userId == userId) _sent = code;
      } on Object catch (error) {
        debugPrint('No s’ha pogut enviar l’idioma: $error');
      }
    });
  }

  void dispose() {
    _session.removeListener(_onSessionChanged);
    _settings.removeListener(_onSettingsChanged);
  }
}
