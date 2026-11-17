import 'dart:convert';

import 'package:app_mobilicat/core/config/env.dart';
import 'package:app_mobilicat/features/auth/services/auth_local_storage.dart';
import 'package:http/http.dart' as http;

class AuthApiService {
  AuthApiService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  Uri _uri(String path) {
    final base = Env.apiUrl.endsWith('/')
        ? Env.apiUrl.substring(0, Env.apiUrl.length - 1)
        : Env.apiUrl;
    return Uri.parse('$base$path');
  }

  /// POST /auth/register
  Future<void> register({
    required String nickname,
    required String email,
    required String password,
    String? preferredName,
  }) async {
    final response = await _client.post(
      _uri('/auth/register'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({
        'nickname': nickname,
        'email': email,
        'password': password,
        if (preferredName != null && preferredName.isNotEmpty)
          'preferredName': preferredName,
      }),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 409) {
        throw Exception('El nickname o el correu electrònic ja estan en ús.');
      }
      throw Exception('No s’ha pogut completar el registre.');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    await _saveTokensFromResponse(data);
  }

  /// POST /auth/google
    Future<void> loginWithGoogle({required String idToken}) async {
      final response = await _client.post(
        _uri('/auth/google'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'idToken': idToken,
        }),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('No s’ha pogut iniciar sessió amb Google.');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      await _saveTokensFromResponse(data);
    }

  /// POST /auth/login
  Future<void> login({
    required String identifier, // Nickname o email
    required String password,
  }) async {
    final response = await _client.post(
      _uri('/auth/login'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({'identifier': identifier, 'password': password}),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 401) {
        throw Exception('Credencials incorrectes.');
      }
      throw Exception('Error en l’inici de sessió.');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    await _saveTokensFromResponse(data);
  }

  /// GET /auth/me: dades del compte de l'usuari identificat.
  ///
  /// Si el token d'accés ha caducat, el renova un cop amb el de refresc i
  /// torna a provar. Llança [SessionExpiredException] si no hi ha sessió
  /// vàlida.
  Future<Map<String, dynamic>> fetchMe() async {
    var accessToken = await AuthLocalStorage.getAccessToken();
    if (accessToken == null || accessToken.isEmpty) {
      throw const SessionExpiredException();
    }

    var response = await _getMe(accessToken);

    if (response.statusCode == 401) {
      accessToken = await _refreshTokens();
      response = await _getMe(accessToken);
    }

    if (response.statusCode == 401) throw const SessionExpiredException();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('No s’han pogut carregar les dades del perfil.');
    }

    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map<String, dynamic>) {
      throw const FormatException('La resposta de /auth/me no és vàlida.');
    }
    return data;
  }

  Future<http.Response> _getMe(String accessToken) {
    return _client.get(
      _uri('/auth/me'),
      headers: {
        'Accept': 'application/json',
        'Authorization': 'Bearer $accessToken',
      },
    );
  }

  /// POST /auth/refresh: renova els tokens i retorna el nou d'accés.
  Future<String> _refreshTokens() async {
    final refreshToken = await AuthLocalStorage.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      throw const SessionExpiredException();
    }

    final response = await _client.post(
      _uri('/auth/refresh'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({'refreshToken': refreshToken}),
    );

    if (response.statusCode == 401) throw const SessionExpiredException();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('No s’ha pogut renovar la sessió.');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    await _saveTokensFromResponse(data);
    return data['accessToken'] as String;
  }

  /// POST /auth/logout: revoca la sessió al servidor i esborra els tokens.
  ///
  /// Els tokens locals s'esborren sempre, encara que el servidor no respongui:
  /// l'usuari ha de poder tancar la sessió sense connexió.
  Future<void> logout() async {
    final refreshToken = await AuthLocalStorage.getRefreshToken();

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
      await AuthLocalStorage.clearTokens();
    }
  }

  Future<void> _saveTokensFromResponse(Map<String, dynamic> data) async {
    final accessToken = data['accessToken'] as String?;
    final refreshToken = data['refreshToken'] as String?;

    if (accessToken != null && refreshToken != null) {
      await AuthLocalStorage.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
    } else {
      throw Exception('No s’han rebut els tokens de sessió.');
    }
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

/// No hi ha cap sessió vàlida: cal tornar a iniciar sessió.
class SessionExpiredException implements Exception {
  const SessionExpiredException();

  @override
  String toString() => 'La sessió ha caducat. Torna a iniciar sessió.';
}
