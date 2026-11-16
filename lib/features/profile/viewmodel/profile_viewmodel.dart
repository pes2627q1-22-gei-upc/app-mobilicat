import 'dart:async';

import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/auth_local_storage.dart';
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
    Future<bool> Function()? hasSession,
  }) : _authApiService = authApiService ?? AuthApiService(),
       _ownsAuthApiService = authApiService == null,
       _localStorage = localStorage ?? ProfileLocalStorage(),
       _hasSession = hasSession ?? AuthLocalStorage.hasSession;

  final AuthApiService _authApiService;
  final bool _ownsAuthApiService;
  final ProfileLocalStorage _localStorage;
  final Future<bool> Function() _hasSession;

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

  /// Comprova la sessió i carrega el perfil de `GET /auth/me`.
  Future<void> load() async {
    _setStatus(ProfileStatus.loading);

    if (!await _hasSession()) {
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
      await AuthLocalStorage.clearTokens();
      if (_disposed) return;

      _profile = null;
      _notice = error.toString();
      _setStatus(ProfileStatus.loggedOut);
    } on Object catch (error) {
      debugPrint('Error carregant el perfil: $error');
      if (_disposed) return;

      _errorMessage = 'No s’han pogut carregar les dades del perfil.';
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
    } finally {
      if (!_disposed) {
        _isLoggingOut = false;
        _profile = null;
        _notice = 'Has tancat sessió correctament.';
        _setStatus(ProfileStatus.loggedOut);
      }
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
    if (_ownsAuthApiService) _authApiService.dispose();
    super.dispose();
  }
}
