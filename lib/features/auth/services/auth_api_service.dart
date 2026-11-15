import 'dart:convert';
import 'package:app_mobilicat/core/config/env.dart';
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
  /// Envia les dades de registre al backend (Task #166)
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await _client.post(
      _uri('/auth/register'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({
        'name': name,
        'email': email,
        'password': password,
      }),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      // Intentem extraure el missatge d'error del backend si existeix
      String errorMessage = 'No s’ha pogut completar el registre.';
      try {
        final body = jsonDecode(response.body);
        if (body is Map && body['message'] != null) {
          errorMessage = body['message'].toString();
        }
      } catch (_) {}

      // Si el correu ja existeix (típic codi 409 o missatge concret)
      if (response.statusCode == 409 || errorMessage.toLowerCase().contains('email')) {
        throw Exception('Aquest correu electrònic ja està registrat.');
      }

      throw Exception(errorMessage);
    }
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}