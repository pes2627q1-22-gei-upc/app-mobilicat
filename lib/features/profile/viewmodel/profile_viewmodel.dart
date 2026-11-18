import 'dart:async';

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

  /// Sessió global.
  final SessionService _session;

  bool _disposed = false;

  ProfileStatus _status = ProfileStatus.loading;
  ProfileStatus get status => _status;

  UserProfile? _profile;
  UserProfile? get profile => _profile;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  /// Missatge puntual per a l'usuari.
  String? _notice;

  String? takeNotice() {
    final notice = _notice;
    _notice = null;
    return notice;
  }

  bool _isLoggingOut = false;
  bool get isLoggingOut => _isLoggingOut;

  bool _isLoading = false;

  /// Activa la simulació del perfil sense necessitat de login.
  static const bool _useTestProfile = false;

  /// Comprova la sessió i carrega el perfil.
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

    // Simulació del perfil sense login.
    if (_useTestProfile) {
      await Future<void>.delayed(const Duration(milliseconds: 300));

      if (_disposed) return;

      _profile = UserProfile(
        userId: 'test-user-001',
        nickname: 'usuari_test',
        email: 'test@mobilicat.cat',
        name: 'Anna Campderrós',
        bio: 'Aquesta és una bio de prova per veure com queda el perfil!',
        birthday: DateTime(1998, 5, 12),
      );

      _errorMessage = null;
      _setStatus(ProfileStatus.loggedIn);
      return;
    }

    // Carrega real del perfil mitjançant el backend.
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
      _session.takeEndReason();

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
      _session.takeEndReason();
    } finally {
      if (!_disposed) {
        _isLoggingOut = false;
        _profile = null;
        _notice = 'Has tancat sessió correctament.';
        _setStatus(ProfileStatus.loggedOut);
      }
    }
  }

  void _onSessionChanged() {
    if (_disposed || _isLoggingOut || _isLoading) return;

    if (!_session.isSignedIn && _status == ProfileStatus.loggedIn) {
      if (_session.takeEndReason() == SessionEndReason.expired) {
        _notice = const SessionExpiredException().toString();
      }

      _profile = null;
      _setStatus(ProfileStatus.loggedOut);
    } else if (_session.isSignedIn && _status == ProfileStatus.loggedOut) {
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
