import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/auth_local_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

enum SessionStatus {
  /// Encara no s'ha llegit la sessió desada (en obrir l'app).
  unknown,
  signedIn,
  signedOut,
}

/// Per què s'ha tancat la sessió, perquè les pantalles ho puguin explicar.
enum SessionEndReason {
  /// L'usuari ha tancat la sessió.
  loggedOut,

  /// El backend ha rebutjat la renovació del token: cal tornar a entrar.
  expired,
}

/// Estat global de la sessió de l'usuari.
///
/// - Els tokens es desen amb AuthLocalStorage (flutter_secure_storage:
///   Keychain a iOS i Keystore a Android).
/// - En obrir l'app, [restore] recupera la sessió desada.
/// - Les pantalles l'escolten (és un ChangeNotifier) per saber si l'usuari
///   està connectat.
/// - Renova el token d'accés amb `POST /auth/refresh` quan el client
///   autenticat rep un 401.
class SessionService extends ChangeNotifier implements AuthTokenProvider {
  SessionService({http.Client? client}) : _client = client ?? http.Client();

  /// Sessió de l'app. Es pot substituir als tests.
  static SessionService instance = SessionService();

  final http.Client _client;

  SessionStatus _status = SessionStatus.unknown;
  SessionStatus get status => _status;
  bool get isSignedIn => _status == SessionStatus.signedIn;

  String? _accessToken;
  String? _refreshToken;

  /// Identificador de l'usuari: el `sub` del token d'accés (JWT). No es
  /// comprova la signatura, només serveix per separar les dades locals de
  /// cada compte. És `null` sense sessió o si el token no es pot llegir.
  String? get userId {
    final token = _accessToken;
    if (token == null) return null;
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final sub = payload is Map ? payload['sub'] : null;
      if (sub is String && sub.isNotEmpty) return sub;
      if (sub is int) return sub.toString();
    } on Object {
      // Token il·legible: no es pot saber de qui és.
    }
    return null;
  }

  /// El que cal fer al backend abans de tancar la sessió, quan els tokens
  /// encara valen (p. ex. deixar de rebre notificacions push).
  Future<void> Function()? beforeSignOut;

  bool _signingOut = false;

  SessionEndReason? _endReason;

  /// Motiu de l'últim tancament de sessió; es consumeix en llegir-lo.
  SessionEndReason? takeEndReason() {
    final reason = _endReason;
    _endReason = null;
    return reason;
  }

  /// Renovació en curs: les peticions que reben un 401 alhora l'esperen
  /// totes, perquè cada token de refresc només serveix una vegada.
  Future<String?>? _refreshing;

  Uri _uri(String path) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path');
  }

  /// Recupera la sessió desada al dispositiu (en obrir l'app).
  ///
  /// No consulta el backend: si el token d'accés ha caducat, el client
  /// autenticat el renovarà a la primera petició.
  Future<void> restore() async {
    try {
      _accessToken = await AuthLocalStorage.getAccessToken();
      _refreshToken = await AuthLocalStorage.getRefreshToken();
    } on Exception catch (error) {
      debugPrint('No s’ha pogut llegir la sessió desada: $error');
      _accessToken = null;
      _refreshToken = null;
    }

    final hasTokens =
        (_refreshToken?.isNotEmpty ?? false) ||
        (_accessToken?.isNotEmpty ?? false);
    _setStatus(hasTokens ? SessionStatus.signedIn : SessionStatus.signedOut);
  }

  @override
  Future<String?> get accessToken async {
    if (_status == SessionStatus.unknown) await restore();
    return _accessToken;
  }

  /// Desa els tokens d'un inici de sessió o registre.
  Future<void> signIn({
    required String accessToken,
    required String refreshToken,
  }) async {
    await AuthLocalStorage.saveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    _endReason = null;
    _setStatus(SessionStatus.signedIn);
  }

  /// Tanca la sessió: la revoca al servidor (`POST /auth/logout`) i esborra
  /// els tokens. Els tokens s'esborren sempre, encara que no hi hagi xarxa.
  Future<void> signOut() async {
    _signingOut = true;
    try {
      await beforeSignOut?.call();
    } on Object catch (error) {
      debugPrint('Error abans de tancar la sessió: $error');
    }
    // Es llegeix després: [beforeSignOut] el pot haver renovat.
    final refreshToken = _refreshToken ?? await _readRefreshToken();

    try {
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _client.post(
          _uri('/auth/logout'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'refreshToken': refreshToken}),
        );
      }
    } on Exception {
      // Sense connexió: el token de refresc caducarà sol al servidor.
    } finally {
      await _end(SessionEndReason.loggedOut);
      _signingOut = false;
    }
  }

  @override
  Future<String?> refreshAccessToken() {
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  /// `POST /auth/refresh`. Si el backend rebutja el token de refresc, la
  /// sessió es tanca. Un error de xarxa no la tanca: es llança l'error i
  /// l'usuari continua connectat.
  Future<String?> _refresh() async {
    final refreshToken = _refreshToken ?? await _readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      await _end(SessionEndReason.expired);
      return null;
    }

    final response = await _client.post(
      _uri('/auth/refresh'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({'refreshToken': refreshToken}),
    );

    // Token de refresc invàlid, caducat o ja fet servir.
    if (response.statusCode == 400 || response.statusCode == 401) {
      await _end(SessionEndReason.expired);
      return null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(tr('No s’ha pogut renovar la sessió.'));
    }

    final tokens = SessionTokens.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
    await AuthLocalStorage.saveTokens(
      accessToken: tokens.accessToken,
      refreshToken: tokens.refreshToken,
    );
    _accessToken = tokens.accessToken;
    _refreshToken = tokens.refreshToken;
    if (!isSignedIn) _setStatus(SessionStatus.signedIn);
    return tokens.accessToken;
  }

  Future<String?> _readRefreshToken() async {
    try {
      return await AuthLocalStorage.getRefreshToken();
    } on Exception {
      return null;
    }
  }

  Future<void> _end(SessionEndReason reason) async {
    final wasSignedIn = isSignedIn;
    _accessToken = null;
    _refreshToken = null;
    try {
      await AuthLocalStorage.clearTokens();
    } on Exception catch (error) {
      debugPrint('No s’han pogut esborrar els tokens: $error');
    }
    if (wasSignedIn) {
      _endReason = _signingOut ? SessionEndReason.loggedOut : reason;
    }
    _setStatus(SessionStatus.signedOut);
  }

  void _setStatus(SessionStatus status) {
    if (_status == status) return;
    _status = status;
    notifyListeners();
  }
}

/// Parella de tokens que retornen login, register i refresh.
class SessionTokens {
  const SessionTokens({required this.accessToken, required this.refreshToken});

  factory SessionTokens.fromJson(Map<String, dynamic> json) {
    final accessToken = json['accessToken'];
    final refreshToken = json['refreshToken'];
    if (accessToken is! String || refreshToken is! String) {
      throw Exception(tr('No s’han rebut els tokens de sessió.'));
    }
    return SessionTokens(accessToken: accessToken, refreshToken: refreshToken);
  }

  final String accessToken;
  final String refreshToken;
}
