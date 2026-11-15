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
      body: jsonEncode({
        'identifier': identifier,
        'password': password,
      }),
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