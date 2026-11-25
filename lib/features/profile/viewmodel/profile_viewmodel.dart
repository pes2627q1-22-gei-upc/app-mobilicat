import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/profile/model/user_profile.dart';
import 'package:app_mobilicat/features/profile/services/profile_local_storage.dart';
import 'package:flutter/foundation.dart';

enum ProfileStatus {
  loading,

  /// No hi ha sessió: es mostren els botons d'iniciar sessió i registrar-se.
  loggedOut,
  loggedIn,

  /// Hi ha sessió però no s'han pogut carregar les dades (p. ex. sense xarxa).
  error,
}

/// Estat de la pestanya Perfil.
class ProfileViewModel extends ChangeNotifier {
  ProfileViewModel({
    AuthApiService? authApiService,
    ProfileLocalStorage? localStorage,
    SessionService? session,
  }) : _session = session ?? SessionService.instance,
       _authApiService =
           authApiService ??
           AuthApiService(session: session ?? SessionService.instance),
       _ownsAuthApiService = authApiService == null,
       _localStorage = localStorage ?? ProfileLocalStorage() {
    _session.addListener(_onSessionChanged);
  }

  final AuthApiService _authApiService;
  final bool _ownsAuthApiService;
  final ProfileLocalStorage _localStorage;

  /// Sessió global: si es tanca o s'inicia des d'una altra banda (o caduca),
  /// el perfil s'actualitza sol.
  final SessionService _session;

  bool _disposed = false;

  ProfileStatus _status = ProfileStatus.loading;
  ProfileStatus get status => _status;

  UserProfile? _profile;
  UserProfile? get profile => _profile;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  /// Missatge puntual per a l'usuari (p. ex. sessió caducada).
  String? _notice;

  String? takeNotice() {
    final notice = _notice;
    _notice = null;
    return notice;
  }

  bool _isLoggingOut = false;
  bool get isLoggingOut => _isLoggingOut;

  bool _isLoading = false;

  /// Descarrega les dades personals de l'usuari (GDPR #212).
  Future<Object?> exportData() async {
    try {
      final data = await _authApiService.exportUserData();
      _notice = tr('Dades exportades correctament.');
      notifyListeners();
      return data;
    } on SessionExpiredException catch (error) {
      _notice = error.toString();
      _setStatus(ProfileStatus.loggedOut);
      return null;
    } on Object catch (error) {
      debugPrint('Error exportant dades: $error');
      _notice = tr('No s’han pogut exportar les dades.');
      notifyListeners();
      return null;
    }
  }

  /// Elimina permanentment el compte de l'usuari (#211).
  Future<bool> deleteAccount() async {
    if (_isLoggingOut) return false;

    _isLoggingOut = true;
    notifyListeners();

    try {
      await _authApiService.deleteAccount();
      _session.takeEndReason();
      _notice = tr('El teu compte ha estat eliminat correctament.');
      _profile = null;
      _setStatus(ProfileStatus.loggedOut);
      return true;
    } on SessionExpiredException catch (error) {
      _notice = error.toString();
      _setStatus(ProfileStatus.loggedOut);
      return false;
    } on Object catch (error) {
      debugPrint('Error eliminant compte: $error');
      _notice = tr('No s’ha pogut eliminar el compte.');
      notifyListeners();
      return false;
    } finally {
      if (!_disposed) {
        _isLoggingOut = false;
      }
    }
  }

  /// Comprova la sessió i carrega el perfil de GET /auth/me.
  Future<void> load() async {
    if (_isLoading) return;

    _isLoading = true;
    try {
      await _load();
    } finally {
      _isLoading = false;
    }
  }

  Future<void> _load() async {
    _setStatus(ProfileStatus.loading);

    if (_session.status == SessionStatus.unknown) {
      await _session.restore();
    }

    if (!_session.isSignedIn) {
      _profile = null;
      _setStatus(ProfileStatus.loggedOut);
      return;
    }

    try {
      final account = await _authApiService.fetchMe();
      final profile = await _localStorage.applyTo(
        UserProfile.fromAccount(account),
      );

      if (_disposed) return;

      _profile = profile;
      _errorMessage = null;
      _setStatus(ProfileStatus.loggedIn);
    } on SessionExpiredException catch (error) {
      // La sessió ja s'ha tancat (SessionService esborra els tokens).
      _session.takeEndReason();

      if (_disposed) return;

      _profile = null;
      _notice = error.toString();
      _setStatus(ProfileStatus.loggedOut);
    } on Object catch (error) {
      debugPrint('Error carregant el perfil: $error');

      if (_disposed) return;

      _errorMessage = tr('No s’han pogut carregar les dades del perfil.');
      _setStatus(ProfileStatus.error);
    }
  }

  /// Desa els canvis del perfil.
  Future<void> saveProfile(UserProfile updated) async {
    await _localStorage.save(updated);

    if (_disposed) return;

    _profile = updated;
    notifyListeners();
  }

  /// Tanca la sessió al servidor i al dispositiu.
  Future<void> logout() async {
    if (_isLoggingOut) return;

    _isLoggingOut = true;
    notifyListeners();

    try {
      await _authApiService.logout();
      // El missatge ja el posa aquesta pantalla.
      _session.takeEndReason();
    } finally {
      if (!_disposed) {
        _isLoggingOut = false;
        _profile = null;
        _notice = tr('Has tancat sessió correctament.');
        _setStatus(ProfileStatus.loggedOut);
      }
    }
  }

  void _onSessionChanged() {
    if (_disposed || _isLoggingOut || _isLoading) return;

    if (!_session.isSignedIn && _status == ProfileStatus.loggedIn) {
      // La sessió s'ha tancat fora d'aquesta pantalla (p. ex. ha caducat
      // mentre es feia una altra petició).
      if (_session.takeEndReason() == SessionEndReason.expired) {
        _notice = const SessionExpiredException().toString();
      }

      _profile = null;
      _setStatus(ProfileStatus.loggedOut);
    } else if (_session.isSignedIn && _status == ProfileStatus.loggedOut) {
      // S'ha iniciat sessió (login o registre): es carrega el perfil.
      unawaited(load());
    }
  }

  void _setStatus(ProfileStatus status) {
    if (_disposed) return;

    _status = status;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _session.removeListener(_onSessionChanged);

    if (_ownsAuthApiService) {
      _authApiService.dispose();
    }

    super.dispose();
  }
}
