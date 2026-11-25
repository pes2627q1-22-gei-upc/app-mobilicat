import 'dart:async';
import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/core/l10n/l10n.dart';
import 'package:app_mobilicat/core/network/authenticated_client.dart';
import 'package:app_mobilicat/features/auth/services/session_service.dart';
import 'package:http/http.dart' as http;

class AuthApiService {
  AuthApiService({http.Client? client, SessionService? session})
    : _client = client ?? http.Client(),
      _ownsClient = client == null,
      _session = session ?? SessionService.instance {
    // Mateix client de base: als tests, una sola resposta simulada per a tot.
    _authClient = AuthenticatedClient(_session, inner: _client);
  }

  /// Per a les peticions públiques (login, registre).
  final http.Client _client;
  final bool _ownsClient;
  final SessionService _session;

  /// Per a les peticions que necessiten la sessió (afegeix el token).
  late final AuthenticatedClient _authClient;

  static const Duration _timeout = Duration(seconds: 20);

  Uri _uri(String path) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path');
  }

  /// POST públic amb un cos JSON. Sense connexió, o si el servidor no respon
  /// a temps, llança un missatge per a l'usuari en lloc de l'error del client
  /// HTTP (p. ex. "ClientException: Failed to fetch").
  Future<http.Response> _postJson(String path, Object body) async {
    try {
      return await _client
          .post(
            _uri(path),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw Exception(tr('No s’ha pogut connectar amb el servidor.'));
    } on http.ClientException {
      throw Exception(tr('No s’ha pogut connectar amb el servidor.'));
    }
  }

  /// POST /auth/register
  Future<void> register({
    required String nickname,
    required String email,
    required String password,
    String? preferredName,
  }) async {
    final response = await _postJson('/auth/register', {
      'nickname': nickname,
      'email': email,
      'password': password,
      if (preferredName != null && preferredName.isNotEmpty)
        'preferredName': preferredName,
    });

    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 409) {
        throw Exception(
          tr('El nickname o el correu electrònic ja estan en ús.'),
        );
      }
      throw Exception(tr('No s’ha pogut completar el registre.'));
    }

    await _startSession(response);
  }

  /// POST /auth/google
  Future<void> loginWithGoogle({required String idToken}) async {
    final response = await _postJson('/auth/google', {'idToken': idToken});

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(tr('No s’ha pogut iniciar sessió amb Google.'));
    }

    await _startSession(response);
  }

  /// POST /auth/login
  Future<void> login({
    required String identifier,
    required String password,
  }) async {
    final response = await _postJson('/auth/login', {
      'identifier': identifier,
      'password': password,
    });

    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 401) {
        throw Exception(tr('Credencials incorrectes.'));
      }
      throw Exception(tr('Error en l’inici de sessió.'));
    }

    await _startSession(response);
  }

  /// GET /auth/me: dades del compte de l'usuari identificat.
  Future<Map<String, dynamic>> fetchMe() async {
    if (await _session.accessToken == null) {
      throw const SessionExpiredException();
    }

    final response = await _authClient.get(
      _uri('/auth/me'),
      headers: {'Accept': 'application/json'},
    );

    if (response.statusCode == 401) {
      throw const SessionExpiredException();
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(tr('No s’han pogut carregar les dades del perfil.'));
    }

    final data = jsonDecode(utf8.decode(response.bodyBytes));

    if (data is! Map<String, dynamic>) {
      throw const FormatException('La resposta de /auth/me no és vàlida.');
    }

    return data;
  }

  /// DELETE /users/me: elimina el compte de l'usuari actual (#211).
  Future<void> deleteAccount() async {
    if (await _session.accessToken == null) {
      throw const SessionExpiredException();
    }

    final response = await _authClient.delete(
      _uri('/users/me'),
      headers: {'Accept': 'application/json'},
    );

    if (response.statusCode == 401) {
      throw const SessionExpiredException();
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(tr('No s’ha pogut eliminar el compte.'));
    }

    // Tanca la sessió localment un cop eliminat al servidor.
    await logout();
  }

  /// GET /users/me/export-data: descarrega les dades personals (#212).
  Future<Map<String, dynamic>> exportUserData() async {
    if (await _session.accessToken == null) {
      throw const SessionExpiredException();
    }

    final response = await _authClient.get(
      _uri('/users/me/export-data'),
      headers: {'Accept': 'application/json'},
    );

    if (response.statusCode == 401) {
      throw const SessionExpiredException();
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(tr('No s’han pogut exportar les dades personals.'));
    }

    final data = jsonDecode(utf8.decode(response.bodyBytes));

    if (data is! Map<String, dynamic>) {
      throw const FormatException('La resposta d’exportació no és vàlida.');
    }

    return data;
  }

  /// Tanca la sessió al servidor i al dispositiu.
  Future<void> logout() => _session.signOut();

  Future<void> _startSession(http.Response response) async {
    final tokens = SessionTokens.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );

    await _session.signIn(
      accessToken: tokens.accessToken,
      refreshToken: tokens.refreshToken,
    );
  }

  void dispose() {
    _authClient.close();

    if (_ownsClient) {
      _client.close();
    }
  }
}

/// No hi ha cap sessió vàlida: cal tornar a iniciar sessió.
class SessionExpiredException implements Exception {
  const SessionExpiredException();

  @override
  String toString() => tr('La sessió ha caducat. Torna a iniciar sessió.');
}
