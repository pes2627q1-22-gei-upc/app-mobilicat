import 'dart:async';

import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/features/auth/services/auth_api_service.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:app_mobilicat/features/profile/model/user_profile.dart';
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
  ProfileViewModel({AuthApiService? authApiService, SessionService? session})
    : _session = session ?? SessionService.instance,
      _authApiService =
          authApiService ??
          AuthApiService(session: session ?? SessionService.instance),
      _ownsAuthApiService = authApiService == null {
    _session.addListener(_onSessionChanged);
  }

  final AuthApiService _authApiService;
  final bool _ownsAuthApiService;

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
  bool _isRefreshing = false;

  bool _isSaving = false;

  /// S'estan desant els canvis del perfil.
  bool get isSaving => _isSaving;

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

  /// Comprova la sessió i carrega el perfil de GET /me i la foto.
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
      final profile = UserProfile.fromAccount(await _authApiService.fetchMe());
      final picture = await _fetchPicture(profile.userId);

      if (_disposed) return;

      _profile = profile.copyWith(picture: picture);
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

  /// Torna a llegir GET /me sense treure el perfil de la pantalla: la
  /// reputació canvia quan els altres valoren les incidències de l'usuari.
  /// Si falla, es queden les dades que hi havia.
  Future<void> refresh() async {
    final current = _profile;
    if (current == null || _isRefreshing || _isLoading || _isSaving) return;

    _isRefreshing = true;
    try {
      final profile = UserProfile.fromAccount(await _authApiService.fetchMe());
      // Mentrestant s'ha editat el perfil o s'ha tancat la sessió.
      if (_isSaving || !identical(_profile, current)) return;
      _setProfile(profile.copyWith(picture: current.picture));
    } on Object catch (error) {
      // Si la sessió ha caducat, ho gestiona _onSessionChanged.
      debugPrint('Error actualitzant el perfil: $error');
    } finally {
      _isRefreshing = false;
    }
  }

  /// La foto de perfil, o null si no en té. Si no es pot carregar, el
  /// perfil es mostra igualment, amb les inicials.
  Future<Uint8List?> _fetchPicture(String userId) async {
    try {
      return await _authApiService.fetchAvatar(userId);
    } on SessionExpiredException {
      rethrow;
    } on Object catch (error) {
      debugPrint('Error carregant la foto de perfil: $error');
      return null;
    }
  }

  /// Desa al backend el que ha canviat d'[updated] respecte del perfil
  /// actual: les dades amb PATCH /me i la foto amb PUT o DELETE /me/avatar.
  ///
  /// Retorna null si tot s'ha desat, o l'error per mostrar-lo. Si les dades
  /// es desen però la foto no, el perfil ja té les dades noves i tornar a
  /// desar només reintenta la foto.
  Future<ProfileUpdateException?> saveProfile(UserProfile updated) async {
    final original = _profile;
    if (original == null || _isSaving) return null;

    _isSaving = true;
    notifyListeners();

    try {
      final changes = updated.changesSince(original);
      if (changes.isNotEmpty) {
        final account = await _authApiService.updateMe(changes);
        _setProfile(
          UserProfile.fromAccount(account).copyWith(picture: original.picture),
        );
      }

      final picture = updated.picture;
      if (!listEquals(picture, original.picture)) {
        if (picture == null) {
          await _authApiService.deleteAvatar();
        } else {
          await _authApiService.uploadAvatar(picture);
        }
        _setProfile(
          _profile?.copyWith(picture: picture, clearPicture: picture == null),
        );
      }
      return null;
    } on ProfileUpdateException catch (error) {
      return error;
    } on SessionExpiredException catch (error) {
      _session.takeEndReason();
      _profile = null;
      _notice = error.toString();
      _setStatus(ProfileStatus.loggedOut);
      return ProfileUpdateException(error.toString());
    } on Object catch (error) {
      debugPrint('Error desant el perfil: $error');
      return ProfileUpdateException(
        tr('No s’ha pogut desar el perfil. Comprova la connexió.'),
      );
    } finally {
      if (!_disposed) {
        _isSaving = false;
        notifyListeners();
      }
    }
  }

  void _setProfile(UserProfile? profile) {
    if (_disposed || profile == null) return;
    _profile = profile;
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
